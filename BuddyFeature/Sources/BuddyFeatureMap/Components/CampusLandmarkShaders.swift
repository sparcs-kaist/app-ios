//
//  CampusLandmarkShaders.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

extension CampusLandmarkLayer {
  /// Shared with the map proof of concept and Buddy Map Admin's preview: change them together, or a
  /// landmark no longer looks the same everywhere.
  ///
  /// Compiled when the layer is added; a `.metal` file would need Xcode's separate Metal toolchain.
  static let shaders = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexIn {
        float3 position [[attribute(0)]];
        float3 normal   [[attribute(1)]];
        float3 color    [[attribute(2)]];
        float2 uv       [[attribute(3)]];
        float2 lightR   [[attribute(4)]];
        float2 lightG   [[attribute(5)]];
        float2 lightB   [[attribute(6)]];
        float2 panelUV  [[attribute(7)]];
    };

    struct Uniforms {
        float4x4 mvp;
        float4x4 model;
        float4 tint;
        float4 flags;
        float4 eye;
        float4 base;
        float4 lower;
        float4 inverseSize;
        float4 floorLevel[3];
    };

    struct VertexOut {
        float4 position [[position, invariant]];
        float3 normal;
        float3 color;
        float3 world;
        float2 uv;
        float3 diffuseLight;
        float2 panelUV;
    };

    vertex VertexOut landmarkVertex(VertexIn in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
        VertexOut out;
        out.position = u.mvp * float4(in.position, 1.0);
        out.world = (u.model * float4(in.position, 1.0)).xyz;
        out.normal = normalize((u.model * float4(in.normal, 0.0)).xyz);
        // Constant clip Z gives reciprocal eye distance after perspective division, so nearer is greater.
        // At a grazing junction two surfaces can round to the same depth: material and incidence decide.
        float facing = abs(dot(out.normal, normalize(u.eye.xyz - out.world)));
        float priority = facing + (u.flags.y == 1. ? 2. : (u.flags.y == 0. ? 1. : 0.));
        out.position.z = 0.125 * (1. + priority * 3.e-6);
        out.color = u.flags.y >= 2.0 ? u.base.rgb : in.color * u.base.rgb;
        out.panelUV = in.panelUV;
        out.uv = in.uv;
        float3 day = float3(in.lightR.x,in.lightG.x,in.lightB.x);
        float3 night = float3(in.lightR.y,in.lightG.y,in.lightB.y);
        // Daylight finish on a subset of untextured surfaces. Restore the original
        // zero UV and baked lighting path at night. st4 retains the light atlas.
        if (in.uv.x < -31.5) {
            if (u.eye.w < .5) { out.diffuseLight = day; return out; }
            out.uv = float2(0.);
        }
        // Surface details carry paired day/night sRGB in st1–3 and opacity in st.x.
        if (u.inverseSize.w >= 20.) {
            out.diffuseLight = mix(day, night, u.eye.w);
            // A building number's light on the wall behind it: only at night, off screen by day.
            if (u.inverseSize.w >= 22. && u.eye.w < .5) out.position = float4(2., 2., 0., 1.);
            return out;
        }
        // Daylight never leaves an outside face pitch black (narrow gaps and soffits baked near zero read as holes).
        day = max(day, float3(.35));
        out.diffuseLight = fmod(u.lower.w,2.) > .5 ? 2.5*mix(day*day,night*night,u.eye.w) : float3(1.);
        return out;
    }

    // In metres, shared by the glazing and its bronze surround at both ends of E9.
    static float2 hallPlan(float3 p) {
        float2 offset = p.xz - float2(16.149,33.081);
        return float2(dot(offset,float2(.994065,.108787)),dot(offset,float2(-.108787,.994065)));
    }

    // Line width and periods are metres. Pixel-footprint filtering prevents distant grid shimmer.
    static float joint(float x, float period, float width) {
        float px = max(fwidth(x), .001);
        float dist = abs(fract(x/period + .5)-.5)*period;
        return (1.0-smoothstep(width*.5-px*.35,width*.5+px*.70,dist))*(1.0-smoothstep(period*.18,period*.44,px));
    }
    // Local axes of the rebuilt 21 m hall. The previous hallPlan is only for the earlier asset.
    static float2 e9Hall(float3 p) {
        float2 d=p.xz-float2(21.670036,78.602991);
        return float2(dot(d,float2(-.99120075,-.13236717)),dot(d,float2(.13236717,-.99120075)));
    }
    static float2 e9Plan(float3 p) {
        float2 d=p.xz-float2(20.28,73.77);
        return float2(dot(d,float2(-.55048074,-.83484786)),dot(d,float2(.83484786,-.55048074)));
    }
    static float e9Foot(float2 uv){
        // Distance to the outside of the square column bases, with the round inner row excluded.
        float x=clamp(round((uv.x-1.9)/8.0285714),0.,7.)*8.0285714+1.9;
        float2 q=abs(uv-float2(x,uv.y<18.1?1.9:34.3));
        float y=clamp(round((uv.y-12.1)/12.),0.,1.)*12.+12.1;
        float2 ends=abs(uv-float2(uv.x<30.?1.9:58.1,y));
        float d=min(length(max(q-.39,0.)),length(max(ends-.39,0.)));
        return min(d,length(max(abs(uv-float2(65.4,1.9))-.39,0.)));
    }
    // Filter the measured 18 mm groove over the pixel footprint. Both the panel and
    // its inset backing converge to the same coverage when a pixel spans the groove.
    static float e9Line(float x,float pitch,float span){
        float d=abs(fract(x/pitch+.5)-.5)*pitch;
        float w=max(span,.001);
        float c=(min(d+.5*w,.009)-max(d-.5*w,-.009))/w;
        return saturate(c)*(1.-smoothstep(.25,.48,w/pitch));
    }
    static float3 e9Surface(float3 p,float3 colour,float night){
        float2 h=e9Hall(p);
        float side=min(abs(h.x),abs(21.-h.x)),endDist=min(abs(h.y),abs(81.609239-h.y));
        float2 widths=max(fwidth(h),float2(.001)); float vy=max(fwidth(p.y),.001);
        bool sideOn=side<endDist;
        float u=sideOn?h.y:h.x,stepU=sideOn?1.23650362:1.23529412;
        float wu=sideOn?widths.y:widths.x;
        float weight=smoothstep(.012,.041,max(wu,vy));
        float seam=max(e9Line(u,stepU,wu),e9Line(p.y-17.298,1.25,vy));
        float3 panel=mix(float3(.373,.276,.263),float3(.141,.109,.133),night);
        float3 grout=mix(float3(.68,.626,.56),float3(.37,.318,.314),night);
        float3 filtered=mix(panel,grout,seam);
        float strength=(1.-smoothstep(.022,.028,min(side,endDist)))*step(17.317,p.y)*step(p.y,27.279);
        return mix(colour,filtered,weight*strength);
    }

    static float e9Cut(float x, float pitch, float width, float span){
        float q=abs(fract(x/pitch+.5)-.5)*pitch;
        float w=max(.001,span);
        return clamp((min(q+w*.5,width*.5)-max(q-w*.5,-width*.5))/w,0.,1.)*(1.-smoothstep(.15,.43,w/pitch));
    }
    static float e9Grid(float2 uv, float y){
        float u=uv.x, v=uv.y;
        float along=0., offset=0., valid=1.;
        if(abs(v)<.004){along=u;offset=1.1953;}
        else if(abs(u)<.004){along=36.2-v;offset=.8506;}
        else if(abs(v-36.2)<.004){
            if(u<=74.9){along=74.9-u;offset=1.0346;}else{along=87.-u;offset=1.2585;}
        }
        else if(abs(v-34.4)<.004){along=136.4-u;offset=1.0585;}
        else if(abs(u-136.4)<.004){along=v;offset=.9089;}
        else if(abs(u-87.)<.004){along=46.5-v;offset=.83765;}
        else if(abs(v-46.5)<.004){along=124.7-u;offset=1.12145;}
        else if(abs(u-124.7)<.004){along=v-34.4;offset=1.2585;}
        else if(abs(u-74.9)<.004){along=v;offset=.8506;}
        else valid=0.;
        float w=max(fwidth(uv).x,fwidth(uv).y);
        float jointX=e9Cut(along-offset-.28749,.9583,.012,w);
        float jointY=e9Cut(y-1.7028,1.026,.012,fwidth(y));
        return 1.-.48*valid*max(jointX,jointY);
    }
    static float e9Column(float2 uv,float y){
        float dy=fwidth(y);
        float x=clamp(floor((uv.x-1.9)/8.0285714+.5),0.,7.)*8.0285714+1.9;
        if(uv.x>62.)x=65.4;
        float z=uv.y<7.?1.9:(uv.y<18.1?12.1:(uv.y<29.?24.1:34.3));
        float2 q=abs(uv-float2(x,z));
        float side=max(q.x,q.y);
        float w=max(fwidth(uv).x,fwidth(uv).y);
        if(y>=8.90||abs(side-.39)>.002)return 1.;
        float seams=e9Cut(y-8.90,1.99,.017,dy);
        float holes=length(float2(abs(min(q.x,q.y)-.23),abs(fract((y-8.90)/.4975)-.5)*.4975));
        float tie=(1.-smoothstep(.009,.02+w*.6,holes))*(1.-smoothstep(.014,.06,w));
        return 1.-.54*seams-.41*tie;
    }
    static float e9Spot(float2 uv){
        float x=5.91+8.0285714*clamp(floor((uv.x-5.91)/8.0285714+.5),0.,5.);
        float d=length(uv-float2(x,2.6));
        float v=uv.y<9.175?6.25:(uv.y<15.1?12.1:(uv.y<21.1?18.1:(uv.y<27.11?24.1:30.12)));
        return exp(-.32*min(d*d,dot(uv-float2(3.85,v),uv-float2(3.85,v))));
    }
    static float e9Seats(float2 uv){
        float x=uv.x<9.925?5.91:(uv.x<17.955?13.94:(uv.x<25.985?21.97:(uv.x<37.33?30.:44.66)));
        float v=uv.y<7.87?5.74:(uv.y<12.075?10.:(uv.y<18.125?14.15:(uv.y<24.15?22.1:(uv.y<28.33?26.2:30.46))));
        float2 a=abs(uv-float2(x,1.46)),b=abs(uv.yx-float2(v,3.85));
        float2 nearSeat=min(abs(a-float2(.68,0.)),float2(20.));
        float2 alongB=abs(b-float2(.68,0.));
        float chair=min(length(max(nearSeat-.20,float2(0.))),length(max(alongB-.20,float2(0.))));
        float base=min(length(a),length(b));
        return 1.-.36*exp(-max(base-.24,0.)*7.)-.25*exp(-chair*7.);
    }
    static float3 e9HallFloor(float3 rgb,float2 h,float night){
        if(h.y<2.46||h.y>21.55||h.x<.36||h.x>20.64)return rgb;
        float x=abs(h.x-10.5);
        float dx=x-clamp(floor((x-1.05)/2.55+.5),0.,3.)*2.55-1.05;
        float dy=h.y-(4.2+3.*clamp(floor((h.y-4.2)/3.+.5),0.,5.));
        float foot=exp(-.47*(dx*dx+dy*dy));
        float wash=exp(-max(0.,h.y-2.47)*.38);
        return rgb+night*(float3(.123,.081,.044)+float3(.088,.065,.040)*foot+float3(.18,.113,.055)*wash);
    }
    static float4 pane(float3 pos, float3 n, float3 tint, constant Uniforms &u) {
        float3 view = normalize(u.eye.xyz-pos);
        float fresnel = pow(1.0-saturate(abs(dot(view,n))), 3.0);
        float sky = smoothstep(-.32,.65,reflect(-view,n).y);
        float night = u.eye.w;
        float3 reflected = mix(tint,float3(.69,.80,.87),.26+.32*sky);
        reflected = mix(reflected,reflected*float3(.31,.38,.50),night);
        float alpha = mix(1.,mix(.105,.53,fresnel),u.flags.z);
        float3 averaged = mix(tint*.83,float3(.52,.40,.28),night);
        float3 color = mix(averaged,reflected,u.flags.z);
        // Blue-green coated curtain wall; the public waiting room stays visible at eye level.
        if (u.base.w == 3.) {
            float grazing = pow(1. - saturate(abs(dot(view,n))), 1.8);
            float3 skyTint = mix(float3(.12,.37,.47),float3(.32,.54,.65),sky);
            color = mix(color,mix(skyTint,skyTint*.30,night),.78);   // dark at night where no lit room is behind
            // Coated glass reflects most of the sky by day (the photos show blue glass, the rooms barely); the lit rooms show at night,
            // through thinner glass so their light comes out of the windows (2026-12-12; face-on .40 -> .26).
            float coating = mix(.66 + .28*grazing, .26 + .50*grazing, night);
            alpha = mix(1.,coating,u.flags.z);
        }
        // N3: blue reflective glass (photo 01 navy from afar, photo 04 sky-blue up close); the lit hall shows at night.
        if (u.base.w == 7.) {
            float grazing = pow(1. - saturate(abs(dot(view,n))), 1.6);
            float3 skyTint = mix(float3(.10,.22,.42),float3(.45,.62,.80),sky);
            color = mix(color,mix(skyTint,skyTint*.32,night),.85);
            alpha = mix(1.,mix(.74 + .22*grazing, .45 + .40*grazing, night),u.flags.z);
        }
        if (u.base.w==10. || u.base.w==14.) {
            float2 hp=e9Hall(pos);
            bool isEnd=u.base.w==10. && abs(dot(n.xz,float2(.13236717,-.99120075)))>.96;
            float graze=pow(1.-saturate(abs(dot(view,n))),2.);
            float3 r=reflect(-view,n);
            float3 skyRGB=mix(float3(.19,.295,.34),float3(.53,.68,.77),smoothstep(-.20,.52,r.y));
            float edge=1.-smoothstep(0.,.07,min(abs(pos.y-23.052),abs(fract(hp.x/1.235294+.5)-.5)*1.235294));
            float variation=isEnd?.042*sin(floor(hp.x/1.235294)*7.38):0.;
            float3 reflection=mix(tint*.64,skyRGB,.72)*(1.+variation);
            reflection*=mix(float3(1.),float3(.18,.245,.35),night);
            float density=mix(isEnd?.338:.148,isEnd?.082:.10,night)+.48*graze;
            if (isEnd) density+=.035*edge;
            color=mix(averaged,reflection,u.flags.z);
            alpha=mix(1.,saturate(density),u.flags.z);
        }
        // N25-1. The low facade reflects the shaded arcade, upper glass reflects open sky.
        if (u.base.w == 17.) {

            float3 dir=reflect(-view,n);
            float r=smoothstep(-.16,.32,dir.y+.009*pos.y);
            float incidence=pow(1.-clamp(abs(dot(n,view)),0.,1.),2.);
            float3 coat=mix(float3(.08,.16,.202),float3(.456,.649,.785),r);
            // Reflect the opposite side of the actual screen in the glazed south face.
            if (abs(pos.z-10.707)<.06 && dir.z>.07) {
                float3 q=pos+dir*((14.04-pos.z)/dir.z);
                float u=q.x+22.68;
                float delta=abs(fract((u-11.34)/11.16+.5)-.5)*11.16;
                float openingY=(u<4.68 ? 6.09+4.31*sqrt(max(0.,1.-u*u/21.9024)) :
                    (delta>4.50 ? .16 : (u>28. ? 5.64 : 4.44)+sqrt(max(0.,20.25-delta*delta))));
                float scr=smoothstep(openingY-.06,openingY+.06,q.y)*(1.-smoothstep(12.05,12.24,q.y))*smoothstep(-.12,.02,u);
                float spine=1.-smoothstep(.005,.05,abs(fract(u/.36+.5)-.5)*.36);
                float blades=1.-smoothstep(.02,.08,abs(fract((q.y-.36)/.16468+.5*fmod(floor(u/.36),2.)+.5)-.5)*.16468);
                float strength=1.-smoothstep(.075,.23,fwidth(q.y));
                coat=mix(coat,float3(.082,.122,.159),scr*(.51+.27*max(blades,spine)*strength));
            }
            coat=coat*mix(float3(1.),float3(.15,.213,.307),night);
            float density=mix(.597+.205*r,.14,night)+.25*incidence;
            color=mix(averaged,coat,u.flags.z);
            alpha=mix(1.,saturate(density),u.flags.z);
        }
        // Preserve the physical frames, screens, floors and furniture. Vary the reflected
        // tree line and interior transmission with view direction and room depth.
        float3 ray=reflect(-view,n);
        float2 across=normalize(float2(-n.z,n.x)+float2(.0001));
        float den=max(.3,abs(dot(view,n)));
        float facing=1.-smoothstep(.32,.84,abs(n.y));
        float2 interior=pos.xz-view.xz*(1.62/den);
        float phase=dot(interior,across)*.126;
        float horizon=ray.y+.12*sin(4.7*ray.x+pos.x*.103)+.079*sin(6.1*ray.z+pos.z*.125);
        float canopy=1.-smoothstep(-.14,.23,horizon+.014*(pos.y-5.));
        float3 landscape=mix(float3(.718,.827,.893),float3(.114,.225,.209),canopy);
        float height=0.;
        for(int i=0;i<12;i++){
            float h=u.floorLevel[i/4][i%4];
            if(h>.01 && h<=pos.y+.008)height=max(height,h);
        }
        float zone=sin(phase*2.1+floor(height*1.9)*3.782);
        float band=smoothstep(.2,.86,zone);
        float warm=smoothstep(.06,.63,sin(height*15.31+phase));
        float3 reflection=landscape*mix(float3(1.),float3(.19,.236,.30),night);
        float detail=u.flags.z*facing;
        float3 lamp=mix(float3(.42,.56,.69),float3(.92,.656,.349),warm);
        color=mix(color,reflection,detail*(.172+.175*fresnel));
        color+=night*detail*band*.22*lamp;
        float lip=1.-smoothstep(.035,.51,abs(pos.y-height));
        color*=1.-.19*lip*detail;
        alpha=mix(alpha,clamp(alpha+.075+.12*canopy-.082*band+.073*fresnel,.095,.93),detail);
        // An interior shade sits 27 cm behind selected upper office panes. Its projected
        // edge moves with the camera, while the glass and real mullions keep their geometry.
        float elev=u.floorLevel[0].y;
        bool office=(abs(elev-4.76)<.02 || abs(elev-3.98)<.02 || abs(elev-4.64)<.02);
        if(office && u.base.w==0. && height>3.5 && abs(n.y)<.22){
            float3 q=pos-view*(.27/den);
            float bay=abs(elev-4.76)<.02?7.2:abs(elev-4.64)<.02?4.32:3.6;
            float along=dot(q.xz,across);
            float index=floor(along/bay+.5);
            float seed=fract(sin(index*34.422+height*12.121)*437.31);
            float y=q.y-height;
            float edge=1.24+1.27*seed;
            float width=max(fwidth(y),.006);
            float cover=smoothstep(edge-width,edge+width,y)*(1.-smoothstep(3.11,3.14,y));
            float margin=abs(fract(along/bay+.5)-.5)*bay;
            cover*=1.-smoothstep(bay*.5-.105,bay*.5-.04,margin);
            cover*=detail*step(.36,seed)*(1.-smoothstep(.09,.24,width));
            float rib=sin(y*118.)*(1.-smoothstep(.012,.035,width));
            float3 shade=mix(float3(.712,.728,.696),float3(.454,.388,.287),night)*(.945+.105*rib);
            color=mix(color,shade,cover*.64);
            alpha=mix(alpha,.72,cover);
        }
        // Kind-5 glass used to get painted bars here. Its frames are real geometry now (window_frame, built per
        // opening), and a painted grid on top of them read as a second, offset cage.
        if (u.tint.w > 1.5) color = float3(dot(color,float3(.299,.587,.114))) * u.tint.rgb;
        return float4(color,alpha);
    }

    // N25-1: the blind is real geometry now (blade_steel); what is left of brick_screen is solid frame and returns.
    static float opening(float3 p,float3 n) { return 1.; }
    struct MappedFinish {
        float4 pigment;
        float3 slope;
        float occlusion;
    };

    // Fixed model-space planes keep texture phase independent of the interpolated normal.
    // A floor uses X/Z. Walls use Z/Y or X/Y so their masonry courses share the same height.
    template <bool useRelief>
    static MappedFinish mapFinish(float3 p, float3 n, float2 period, bool masonry,
                                  texture2d<float> pigment, texture2d<float> normalMap) {
        constexpr sampler finishSampler(coord::normalized, address::repeat, filter::linear,
                                        mip_filter::linear, max_anisotropy(4));
        float3 weights = max(abs(n) - .18, 0.);
        weights *= weights;
        weights *= weights;
        // Mortar joints have a visible direction. Keep the crossfade on a rounded brick edge narrow.
        if (masonry) {
            weights *= weights;
            weights *= weights;
        }
        weights /= dot(weights, float3(1.));
        const uint3 uAxis(2, 0, 0), vAxis(1, 2, 1);
        float3 dx = dfdx(p), dy = dfdy(p);
        MappedFinish result = { float4(0.), float3(0.), 0. };
        for (uint plane = 0; plane < 3; ++plane) {
            float w = weights[plane];
            if (w == 0.) continue;
            uint u = uAxis[plane], v = vAxis[plane];
            float2 uv = float2(p[u], p[v]) / period;
            gradient2d footprint(float2(dx[u], dx[v]) / period, float2(dy[u], dy[v]) / period);
            float4 colour = is_null_texture(pigment) ? float4(.90, .90, .90, .65)
                                                      : pigment.sample(finishSampler, uv, footprint);
            result.pigment += w * colour;
            if (useRelief) {
                float4 detail = normalMap.sample(finishSampler, uv, footprint);
                float3 local = detail.rgb * 2. - 1.;
                float2 slope = local.xy / max(local.z, .1);
                result.slope[u] += w * slope.x;
                result.slope[v] += w * slope.y;
                result.occlusion += w * detail.a;
            }
        }
        // Project the texture-space slope onto the actual surface, including bevels and undersides.
        result.slope -= n * dot(n, result.slope);
        return result;
    }

    fragment void screenDepthFragment(VertexOut in [[stage_in]]) {
        if(opening(in.world,normalize(in.normal))<0.) discard_fragment();
    }
    fragment float4 landmarkFragment(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                                     texture2d<float> image [[texture(0)]], texture2d<float> relief [[texture(1)]], texture3d<float> spill [[texture(2)]], texture2d<float> panelLight [[texture(3)]], texture2d<float> finish [[texture(4)]], texture2d<float> cloth [[texture(5)]], texture2d<float> timber [[texture(6)]], texture2d_array<float> contact [[texture(7)]], sampler imageSampler [[sampler(0)]]) {
        // Vertex colour x material colour x texture: whichever the model does not have is white.
        float3 n = normalize(in.normal);
        if (in.uv.x < -31.5) {
            float3 rgb = in.diffuseLight;
            float alpha = saturate(-in.uv.x - 32.);
            if (u.flags.y == 1.) {
                float3 ray = normalize(u.eye.xyz - in.world);
                float rim = pow(1.-saturate(abs(dot(n,ray))),4.);
                float sky = smoothstep(-.14,.36,reflect(-ray,n).y);
                rgb = mix(rgb,float3(.58,.70,.83),(.035+.22*rim)*sky);
                alpha = mix(alpha,.96,rim);
            }
            if (u.tint.w > 1.5) rgb = float3(dot(rgb,float3(.299,.587,.114))) * u.tint.rgb;
            return float4(rgb,alpha);
        }
        float3 base = in.color * image.sample(imageSampler, in.uv).rgb;
        if (u.inverseSize.w >= 22.) {
            float3 glow = in.diffuseLight;
            if (u.tint.w > 1.5) glow = float3(dot(glow,float3(.299,.587,.114))) * u.tint.rgb;
            return float4(glow, saturate(in.uv.x));
        }
        if (u.inverseSize.w >= 20.) {
            float3 color = in.diffuseLight;
            float alpha = 1.;
            if (u.flags.y == 1.) {
                float3 ray = normalize(u.eye.xyz - in.world);
                float rim = pow(1.-saturate(abs(dot(n,ray))),4.);
                float sky = smoothstep(-.14,.36,reflect(-ray,n).y);
                float3 reflection = mix(float3(.64,.76,.86),float3(.14,.21,.31),u.eye.w);
                color = mix(color,reflection,(.08+.24*rim)*sky);
                alpha = mix(saturate(in.uv.x),.96,rim);
            }
            if (u.tint.w > 1.5) color = float3(dot(color,float3(.299,.587,.114))) * u.tint.rgb;
            return float4(color,alpha);
        }
        if (u.flags.y == 1.) return pane(in.world,n,base,u);
        if (u.lower.w > 1.5 && u.flags.y == 0. && dot(n, u.eye.xyz - in.world) < 0.) {
            // The room side of a facade wall: painted plaster, lit like the rooms (daylight from the windows, lamps at night).
            float3 plaster = float3(.86,.84,.80) * mix(float3(.80,.80,.79), float3(.74,.62,.46), u.eye.w);
            if (u.tint.w>1.5) plaster=float3(dot(plaster,float3(.299,.587,.114))) * u.tint.rgb;
            return float4(plaster, 1.0);
        }
        float reliefResponse=1.0;
        float faceKind=floor(u.inverseSize.w*.5);
        float aperture=faceKind==8. ? opening(in.world,n):1.;
        if (aperture<0.) discard_fragment();
        if (faceKind == 9. && u.flags.z > .5) {
            // This scan carries an object-specific tangent-space normal map on its unwrapped UVs.
            float2 ux = dfdx(in.uv), uy = dfdy(in.uv);
            float3 px = dfdx(in.world), py = dfdy(in.world);
            float det = ux.x*uy.y - ux.y*uy.x;
            if (abs(det)>1.e-12) {
                float3 rawT = (px*uy.y - py*ux.y)*sign(det);
                float3 rawB = (py*ux.x - px*uy.x)*sign(det);
                float3 tangent = rawT-n*dot(n,rawT);
                if (dot(tangent,tangent)>1.e-18) {
                    tangent=normalize(tangent);
                    float3 bitangent=cross(n,tangent)*sign(dot(cross(n,tangent),rawB));
                    float3 sampleN=relief.sample(imageSampler,in.uv).xyz*2.-1.;
                    float3 fine=normalize(tangent*sampleN.x+bitangent*sampleN.y+n*sampleN.z);
                    float3 key=normalize(float3(-.43,.73,.55));
                    reliefResponse=1.+(dot(fine,key)-dot(n,key))*mix(.29,.15,u.eye.w);
                    n=fine;
                }
            }
        } else if (u.flags.z > 0.5 && u.flags.y==0. && faceKind!=8.) {  // the steel blind takes no brick finish
            float2 metres = faceKind==8. ? float2(2.025,1.35) : faceKind==7. ? float2(1.80,1.20) : (u.flags.w>.10 ? float2(1.24):float2(1.18));
            MappedFinish surface = mapFinish<true>(in.world, n, metres, faceKind==7. || faceKind==8., finish, relief);
            base *= mix(float3(1.), surface.pigment.rgb/.90, .86);
            float3 coarse = n;
            float reliefStrength = u.flags.w > .02 && u.flags.w < .08 ? .40 : .65;
            n = normalize(n + reliefStrength * surface.slope);
            base *= mix(1., surface.occlusion, reliefStrength * 1.2);
            float3 key=normalize(float3(-.43,.73,.55));
            reliefResponse=1.+(dot(n,key)-dot(coarse,key))*mix(.19,.07,u.eye.w)*(1.1-.32*surface.pigment.a);
        }
        // Diffuse lighting (including direct shadows and indirect bounce) comes from the Cycles bake.
        float3 lighting = in.diffuseLight;
        if (in.panelUV.x > .003 && !is_null_texture(panelLight)) {
            constexpr sampler page(coord::normalized,address::clamp_to_edge,filter::linear);
            float3 energy=panelLight.sample(page,in.panelUV).rgb;
            lighting=2.5*energy*energy;
        }
        if (u.flags.y == 2. && faceKind == 6. && in.world.y > 19.68 && in.world.y < 28.) {
            float2 room = hallPlan(in.world);
            float depth = abs(room.y);
            if (abs(room.x) < 9.95 && depth > 21.75 && depth < 40.9) {
                // Evaluate irradiance at the opaque surface hit by the depth buffer.
                // The rectangular coffer rows sit at 26, 30 and 34 m on either side.
                float xLamp = clamp(round(room.x / 5.8), -1., 1.) * 5.8;
                float zLamp = clamp(round((depth - 26.) / 4.), 0., 2.) * 4. + 26.;
                float2 localRay = float2(xLamp - room.x, (zLamp - depth) * sign(room.y));
                float3 toLight = float3(.994065*localRay.x-.108787*localRay.y,
                                        27.52-in.world.y,.108787*localRay.x+.994065*localRay.y);
                float d2 = dot(toLight,toLight);
                float incidence = saturate(dot(n, toLight * rsqrt(max(d2,.01))));
                float pool = incidence * 32. / (d2 + 32.);
                float daylight = smoothstep(22.,40.9,depth);
                lighting += mix(float3(.15,.18,.21)*daylight, float3(.32,.22,.13)*pool, u.eye.w);
                if (int(floor(in.uv.x*19.)) == 17) lighting += float3(.8,.56,.30)*u.eye.w;
            }
        }
        // Spine grooves repeat in real centimetres on the new stack rows only.
        if (u.base.w == 6. && abs(n.y) < .55) {
            float2 local = float2(in.world.x+21.12,-in.world.z+11.35);
            float along = dot(local, float2(-.5501,.8351));
            float depth = dot(local, float2(.8351,.5501));
            float level = in.world.y > 12.88 ? 12.92 : 8.92;
            float rowDepth = level > 12. ? 19. : 16.;
            int slot = int(floor(in.uv.x*19.));
            if (along > 19.65 && along < 39.54 && abs(depth-rowDepth)<2.02 &&
                in.world.y-level>.06 && in.world.y-level<1.57 &&
                (slot==4 || slot==6 || slot==7 || slot==9 || slot==11 || slot==12)) {
                float groove=joint(depth+.013*floor((in.world.y-level)/.398),.057,.0036);
                float band=joint(in.world.y-level-.145,.399,.009);
                base*=1.-.34*groove;
                base=mix(base,float3(.82,.79,.69),band*.33*(1.-groove));
            }
        }
        if (u.base.w == 4. && n.y > .7) base *= float3(.80,.96,.80);
        if (u.base.w == 5.) {
            // Fine module joints read on the folded canopy without adding thin overlapping faces.
            float2 xy=float2(dot(in.world.xz,float2(.792,-.610)),dot(in.world.xz,float2(-.610,-.792)));
            float jointMask=max(joint(xy.x,1.31,.018),joint(xy.y,.67,.012));
            base=mix(base,float3(.47,.53,.55),jointMask*.47);
        }
        float3 color = reliefResponse*base*pow(max(lighting,float3(0.)),float3(1./2.2));
        float kind=floor(u.inverseSize.w*.5);
        float3 p=in.world;
        if (kind>=1. && kind<=3. && n.y>.52) {
            float rib;
            if (kind==1.) {
                float2 axis = abs(n.x)>abs(n.z) ? p.zx:p.xz;
                rib=.062*joint(axis.y,.36,.025)+.035*joint(axis.x+.11*fmod(floor(axis.y/.36),2.),.28,.014);
            } else if (kind==2.) {
                rib=.067*joint(p.x,.76,.025)+.026*joint(p.z,5.6,.018);
            } else {
                rib=.038*max(joint(p.x,2.45,.028),joint(p.z,3.1,.027));
            }
            color*=1.-rib;
        }
        // Architectural joints belong to the fixed face, independently of the fine finish normal.
        float3 panelPlane = n;
        if (kind==4. || u.base.w==1.) {
            float3 g = cross(dfdx(p), dfdy(p));
            panelPlane = g * rsqrt(max(dot(g,g), 1.e-30));
        }
        if (kind==4. && abs(panelPlane.y)<.35 && dot(panelPlane,panelPlane)>.5) {
            float along=dot(p,normalize(cross(float3(0,1,0),panelPlane)));
            color*=1.-.050*max(joint(along,1.90,.025),joint(p.y,1.14,.018));
        }
        if (u.flags.y==2.) {
            int swatch=int(floor(in.uv.x*19.));
            if (n.y>.70 && !is_null_texture(contact)) {
                float gap=.23;int layer=-1;
                for(int i=0;i<12;i++){float diff=abs(p.y-u.floorLevel[i/4][i%4]);if(diff<gap){layer=i;gap=diff;}}
                if(layer>=0){
                    constexpr sampler floors(coord::normalized,address::clamp_to_edge,filter::linear);
                    float occlusion=contact.sample(floors,(p.xz-u.lower.xz)*u.inverseSize.xz,uint(layer)).r;
                    color*=mix(1.,occlusion,.92*(1.-smoothstep(.12,.23,gap)));
                }
            }
            if (u.base.w==16. && swatch==13 && abs(p.y-19.405)<.01 && n.y>.7) color=e9HallFloor(color,e9Hall(p),u.eye.w);
            if (swatch==2 && n.y>.65) color*=1.-.055*max(joint(p.x,1.2,.011),joint(p.z,.6,.010));
            if ((swatch==3 || swatch==4) && !is_null_texture(timber)) {
                MappedFinish grain = mapFinish<false>(p, n, float2(.92,2.10), false, timber, timber);
                color*=mix(float3(1.),grain.pigment.rgb/.89,.92);
            }
            if (swatch==14 && !is_null_texture(cloth)) {
                float2 q = float2(dot(p.xz,float2(.994,.109)),dot(p.xz,float2(-.109,.994)));
                float3 yarn=cloth.sample(imageSampler,q/2.40).rgb;
                color*=yarn/float3(.60,.73,.85);
                // Contract carpet changes pile direction by quarter turns at each tile.
                color*=1.-.09*max(joint(q.x,.60,.012),joint(q.y,.60,.012));
            }
        }
        if (u.flags.y == 3.) color = mix(base,float3(1.,.89,.68),u.eye.w);
        if (u.flags.w > .10) {
            float3 view = normalize(u.eye.xyz-in.world);
            float fresnel = pow(1.-saturate(abs(dot(view,n))),2.3);
            color += u.flags.w*fresnel*mix(float3(.43,.49,.53),float3(.16,.21,.29),u.eye.w);
        }
        if (u.base.w == 1.0) {
            // The panel joints continue from the copper cheeks across the underside.
            float2 plan = hallPlan(in.world);
            float recessedHead = smoothstep(39.65,40.75,abs(plan.y))
                               * smoothstep(25.87,26.12,in.world.y)*smoothstep(.15,.68,-n.y);
            color *= mix(float3(1.),float3(.52,.56,.62),recessedHead);
            float axial = abs(dot(panelPlane.xz,float2(-.108787,.994065)));
            float2 sheet = abs(panelPlane.y) > .65 ? plan : float2(axial > .65 ? plan.x : plan.y,in.world.y);
            float2 grid = sheet/1.22;
            float2 width = max(fwidth(grid),float2(.001));
            float2 edge = abs(fract(grid+.5)-.5);
            float2 seam = 1.-smoothstep(float2(.004),.004+width,edge);
            color *= 1.-.13*max(seam.x,seam.y)*(1.-smoothstep(.10,.35,max(width.x,width.y)));
        }
        if (u.base.w==19.) {
            // The slats stay separate. Retain the sheet's sun/shade contrast while suppressing baked streaks.
            float q=.80+.20*max(n.y,0.);

            // Integrated shading along the depth of each folded sheet. Fade below pixel scale.
            float d=min(min(p.x+22.68,14.04-p.z),p.z+6.12);
            float front=clamp((d-.029)/.210,0.,1.);
            float weight=1.-smoothstep(.095,.385,fwidth(d));
            float roll=mix(.94,1.24-.74*front+.079*(1.-smoothstep(.01,.19,front)),weight);
            color=mix(color,color*float3(.84,.88,.92)*q,1.-u.eye.w)*roll;
        }
        if (u.base.w==20.) color*=float3(.78,.84,.88);
        if (u.base.w==15.) color*=e9Grid(e9Plan(p),p.y);
        if (u.base.w==13.) color*=e9Column(e9Plan(p),p.y);
        if (u.base.w==8. || u.base.w==9.) color=e9Surface(p,color,u.eye.w);
        bool paved=u.base.w==11. || u.base.w==12.;
        if (paved && n.y>.65 && p.y<6.) {
            float2 uv=e9Plan(p);
            float dist=e9Foot(uv);
            color*=1.-.38*exp(-dist*4.2)-.105*exp(-dist*1.12);
        }
        if (u.base.w==13. && p.y<8.9) {
            float2 uv=e9Plan(p);
            float base=uv.x>60.?1.573:(uv.x>54.75?min(1.573,uv.x*.02622):0.);
            float foot=min(abs(p.y-base),abs(p.y-4.92));
            color*=1.-.28*exp(-foot*3.4)*(1.-smoothstep(.03,.2,e9Foot(uv)));
        }
        if (u.base.w==12. && n.y>.65) {
            float2 d=e9Plan(p);
            color+=u.eye.w*float3(.29,.226,.153)*e9Spot(d);
            color*=e9Seats(d);
        }
        if (u.eye.w>.5 && fmod(u.inverseSize.w,2.)>.5 && u.flags.y==0.) {
            constexpr sampler volumeSampler(coord::normalized,address::clamp_to_zero,filter::linear);
            float glow = spill.sample(volumeSampler,(in.world-u.lower.xyz)*u.inverseSize.xyz).r;
            if (u.base.w==18. && n.y>.60 && p.y<.26) {
                bool room=(p.x>=-20.40 && p.x<=6.44 && p.z<=10.66 && p.z>=-5.01) || (p.x>6.44 && p.z<=.52 && p.z>=-3.5864);
                float3 at=(in.world+float3(0.,.43,0.)-u.lower.xyz)*u.inverseSize.xyz;
                float pool=spill.sample(volumeSampler,at).r;
                if (!room) color+=float3(.465,.298,.148)*max(glow,pool);
            } else if (paved && n.y>.60 && p.y<6.) {
                // The lower edge of the volume is close to the paving. Measure on the
                // exposed side just above it so the ground layer does not sample zero.
                float3 at=(in.world+float3(0.,.43,0.)-u.lower.xyz)*u.inverseSize.xyz;
                float raised=spill.sample(volumeSampler,at).r;
                float lightPool=max(glow,raised*.93);
                color+=float3(.295,.179,.083)*lightPool;
            } else {
                color += float3(.15,.088,.044)*glow;
            }
        }
        // Small-scale differences are fixed to the actual exposed surface and fade at distance.
        if(u.flags.y==0. && u.base.w!=19.) {
            float2 matUV=abs(n.y)>.68?p.xz:float2(abs(n.x)>abs(n.z)?p.z:p.x,p.y);
            float2 footprint=fwidth(matUV);
            float strength=1.-smoothstep(.022,.132,max(footprint.x,footprint.y));
            float2 cell=floor(matUV*float2(19.,22.));
            float3 v=fract(float3(cell.xyx)*.1031);
            v+=dot(v,v.yzx+33.33);
            float speck=fract((v.x+v.y)*v.z)-.5;
            float glint=powr(saturate(dot(reflect(normalize(p-u.eye.xyz),n),normalize(float3(.38,.8,.48)))),14.);
            color*=1.+.046*strength*speck;
            color+=float3(.079,.088,.095)*glint*clamp(u.flags.w*3.,0.,1.)*(1.-.81*u.eye.w);
            color*=1.-.217*(1.-smoothstep(.02,.62,p.y))*(1.-smoothstep(.39,.90,abs(n.y)));
        }
        if(u.flags.y==2. && u.eye.w>.01){
            float h0=0.;
            for(int j=0;j<12;j++){
                float h=u.floorLevel[j/4][j%4];
                if(h>.01 && h<=p.y+.01)h0=max(h0,h);
            }
            float warmth=.5+.5*sin(h0*1.17+p.x*.156+p.z*.113);
            color*=mix(float3(.817,.892,1.01),float3(1.08,.993,.863),warmth);
        }
        if (u.tint.w>1.5) color=float3(dot(color,float3(.299,.587,.114))) * u.tint.rgb;
        return float4(color, 1.0);
    }

    // The box around a model, at a depth of its own.
    struct Box { float4x4 transform; float4 lower; float4 upper; };
    vertex float4 clearVertex(uint id [[vertex_id]], constant Box &box [[buffer(1)]]) {
        const int corners[36] = {0,1,3, 0,3,2, 4,5,7, 4,7,6, 0,1,5, 0,5,4, 2,3,7, 2,7,6, 0,2,6, 0,6,4, 1,3,7, 1,7,5};
        int corner = corners[id];
        float3 at = select(box.lower.xyz, box.upper.xyz, bool3(corner & 1, corner & 2, corner & 4));
        float4 position = box.transform * float4(at, 1);
        position.z = box.upper.w * position.w;
        return position;
    }

    // A plain building, at its own depth or a given one.
    struct Ground { float4x4 transform; float4 depth; };
    vertex float4 buildingVertex(uint id [[vertex_id]], const device float3 *vertices [[buffer(0)]], constant Ground &ground [[buffer(1)]]) {
        float4 position = ground.transform * float4(vertices[id], 1);
        // Measured as the landmarks are, or the two can't be told apart.
        position.z = ground.depth.x >= 0 ? ground.depth.x * position.w : 0.125;
        return position;
    }
    """
}
