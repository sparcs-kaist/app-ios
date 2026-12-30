//
//  CampusLandmarkLayer.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import MetalKit
import os
import simd
import BuddyDomain
@preconcurrency import MapLibre

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// Draws the 3D landmarks with MapLibre's own camera.
///
/// MapLibre's buildings leave no depth another layer can test against, so this one clears the depth
/// around its models, sorts them out among themselves, and clears it again for the layers above.
/// They are therefore always in front of the plain buildings.
final class CampusLandmarkLayer: MLNCustomStyleLayer {
  /// What a style makes of the models' real colours.
  struct Tint {
    let color: SIMD3<Float>
    /// 0 keeps the colours, 1 makes them grey before `color` is applied.
    let grey: Float
    /// With the lights on.
    let isNight: Bool

    init(style: CampusMapStyle, isDark: Bool) {
      (color, grey, isNight) = switch style {
      // Its buildings are plain red, day or night.
      case .nightCity: ([0.56, 0.16, 0.18], 1, false)
      case .austin: ([1, 1, 1], 1, isDark)
      default: ([1, 1, 1], 0, isDark)
      }
    }
  }

  var models: [(landmark: CampusLandmark, model: CampusLandmarkModel)] = []

  private let tint: Tint
  private let minimumZoom: Double
  private var pipelines: Pipelines?

  private struct Pipelines {
    let solid, glass, glassDepth, clear: any MTLRenderPipelineState
    let nearest, same, always: any MTLDepthStencilState
    let white: any MTLTexture
  }

  init(identifier: String, tint: Tint, minimumZoom: Double) {
    self.tint = tint
    self.minimumZoom = minimumZoom
    super.init(identifier: identifier)
  }

  // MARK: - Setup

  override func didMove(to mapView: MLNMapView) {
    let resource = mapView.backendResource()
    guard let device = resource.device, let view = resource.mtkView else { return }
    do {
      pipelines = try Self.makePipelines(device: device, colorFormat: view.colorPixelFormat, sampleCount: view.sampleCount)
    } catch {
      logger.error("Landmarks can't be drawn: \(error.localizedDescription, privacy: .public)")
    }
  }

  override func willMove(from mapView: MLNMapView) {
    models = []
    pipelines = nil
  }

  private static func makePipelines(device: any MTLDevice, colorFormat: MTLPixelFormat, sampleCount: Int) throws -> Pipelines? {
    let options = MTLCompileOptions()
    // The glass is drawn twice, and has to land on the same depth.
    options.preserveInvariance = true
    let library = try device.makeLibrary(source: shaders, options: options)

    func pipeline(vertex: String, fragment: String?, blends: Bool = false) throws -> any MTLRenderPipelineState {
      let descriptor = MTLRenderPipelineDescriptor()
      descriptor.vertexFunction = library.makeFunction(name: vertex)
      descriptor.fragmentFunction = fragment.flatMap(library.makeFunction)
      if vertex == "landmarkVertex" {
        descriptor.vertexDescriptor = MTKMetalVertexDescriptorFromModelIO(CampusLandmarkModel.vertexDescriptor)
      }
      descriptor.rasterSampleCount = sampleCount
      descriptor.depthAttachmentPixelFormat = .depth32Float_stencil8
      descriptor.stencilAttachmentPixelFormat = .depth32Float_stencil8
      let color = descriptor.colorAttachments[0]
      color?.pixelFormat = colorFormat
      if fragment == nil { color?.writeMask = [] }
      color?.isBlendingEnabled = blends
      color?.sourceRGBBlendFactor = .sourceAlpha
      color?.destinationRGBBlendFactor = .oneMinusSourceAlpha
      color?.sourceAlphaBlendFactor = .one
      color?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
      return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    func depth(_ compare: MTLCompareFunction, writes: Bool) -> (any MTLDepthStencilState)? {
      let descriptor = MTLDepthStencilDescriptor()
      descriptor.depthCompareFunction = compare
      descriptor.isDepthWriteEnabled = writes
      return device.makeDepthStencilState(descriptor: descriptor)
    }

    let pixel = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
    // Nearer is greater here, which keeps thin details apart at any distance.
    guard let nearest = depth(.greater, writes: true), let same = depth(.equal, writes: false),
          let always = depth(.always, writes: true), let white = device.makeTexture(descriptor: pixel) else { return nil }
    white.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 255, count: 4), bytesPerRow: 4)

    return Pipelines(
      solid: try pipeline(vertex: "landmarkVertex", fragment: "landmarkFragment"),
      glass: try pipeline(vertex: "landmarkVertex", fragment: "landmarkFragment", blends: true),
      glassDepth: try pipeline(vertex: "landmarkVertex", fragment: nil),
      clear: try pipeline(vertex: "clearVertex", fragment: nil),
      nearest: nearest, same: same, always: always, white: white
    )
  }

  // MARK: - Drawing

  /// Laid out as the shaders read it.
  private struct Uniforms {
    var transform: simd_float4x4
    /// The camera among the model's own coordinates, then 1 at night.
    var eye: SIMD4<Float>
    /// The colour, then how grey.
    var tint: SIMD4<Float>
    /// The lower corner, then how clear the glass is.
    var lower: SIMD4<Float>
    /// The upper corner, then the depth to clear to.
    var upper: SIMD4<Float>
  }

  override func draw(in mapView: MLNMapView, with context: MLNStyleLayerDrawingContext) {
    guard let encoder = renderEncoder else { return }
    // MapLibre's buildings leave culling on, and it takes for granted that a custom layer turned it off.
    // With nothing to draw here either, or every icon and letter above loses half of itself.
    encoder.setCullMode(.none)
    guard context.zoomLevel > minimumZoom, !models.isEmpty, let pipelines else { return }

    // From afar the rooms are too small to see, and are half of all there is to draw.
    let clarity = Float(min(max(context.zoomLevel - 15.8, 0), 1))
    let projection = simd_double4x4(context.projectionMatrix)
    let visible = models.compactMap { landmark, model in
      uniforms(for: landmark, model: model, projection: projection, zoom: context.zoomLevel, clarity: clarity).map { (model, $0) }
    }
    guard !visible.isEmpty else { return }

    func clear(to depth: Float) {
      encoder.setRenderPipelineState(pipelines.clear)
      encoder.setDepthStencilState(pipelines.always)
      for var (_, uniforms) in visible {
        uniforms.upper.w = depth
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 36)
      }
    }

    func draw(_ pipeline: any MTLRenderPipelineState, _ depth: any MTLDepthStencilState, where isIncluded: (CampusLandmarkModel.Part) -> Bool) {
      encoder.setRenderPipelineState(pipeline)
      encoder.setDepthStencilState(depth)
      for var (model, uniforms) in visible {
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentTexture(model.texture ?? pipelines.white, index: 0)
        for part in model.parts where isIncluded(part) {
          var surface = part.surface
          encoder.setVertexBytes(&surface, length: MemoryLayout<CampusLandmarkModel.Surface>.stride, index: 2)
          encoder.setFragmentBytes(&surface, length: MemoryLayout<CampusLandmarkModel.Surface>.stride, index: 2)
          encoder.setVertexBuffer(part.mesh.vertexBuffers[0].buffer, offset: part.mesh.vertexBuffers[0].offset, index: 0)
          for submesh in part.mesh.submeshes {
            encoder.drawIndexedPrimitives(
              type: submesh.primitiveType, indexCount: submesh.indexCount, indexType: submesh.indexType,
              indexBuffer: submesh.indexBuffer.buffer, indexBufferOffset: submesh.indexBuffer.offset
            )
          }
        }
      }
    }

    clear(to: 0)
    draw(pipelines.solid, pipelines.nearest) { !$0.isGlass && (clarity > 0 || !$0.isInside) }
    // Only the nearest pane shows, so that they need no sorting.
    draw(pipelines.glassDepth, pipelines.nearest) { $0.isGlass }
    draw(pipelines.glass, pipelines.same) { $0.isGlass }
    clear(to: 1)
  }

  /// Nil for a landmark out of sight. In double precision: the world is 10^8 points wide up close.
  private func uniforms(
    for landmark: CampusLandmark, model: CampusLandmarkModel, projection: simd_double4x4, zoom: Double, clarity: Float
  ) -> Uniforms? {
    // MapLibre's world is Web Mercator, 512 points wide at zoom 0: x east, y south, z up in metres.
    let worldSize = 512 * pow(2, zoom)
    let latitude = landmark.latitude * .pi / 180
    let x = (landmark.longitude + 180) / 360 * worldSize
    let y = (0.5 - log((1 + sin(latitude)) / (1 - sin(latitude))) / (4 * .pi)) * worldSize
    let pointsPerMetre = worldSize / (40_075_016.686 * cos(latitude)) * landmark.scale
    // Rises from the ground as the plain buildings do.
    let height = landmark.scale * min((zoom - minimumZoom) / 0.4, 1)
    let angle = landmark.bearing * .pi / 180
    let (c, s) = (cos(angle), sin(angle))
    let transform = projection * simd_double4x4(columns: (
      SIMD4(c * pointsPerMetre, s * pointsPerMetre, 0, 0),
      SIMD4(0, 0, height, 0),
      SIMD4(-s * pointsPerMetre, c * pointsPerMetre, 0, 0),
      SIMD4(x, y, 0, 1)
    ))

    // Half a metre around, so clearing covers every pixel the model touches.
    let lower = SIMD3<Double>(model.lower) - 0.5, upper = SIMD3<Double>(model.upper) + 0.5
    let corners = (0..<8).map { corner in
      transform * SIMD4(corner & 1 == 0 ? lower.x : upper.x, corner & 2 == 0 ? lower.y : upper.y, corner & 4 == 0 ? lower.z : upper.z, 1)
    }
    if corners.allSatisfy({ $0.w <= 0 }) || corners.allSatisfy({ $0.x < -$0.w }) || corners.allSatisfy({ $0.x > $0.w })
        || corners.allSatisfy({ $0.y < -$0.w }) || corners.allSatisfy({ $0.y > $0.w }) { return nil }

    let eye = transform.inverse * SIMD4(0, 0, 1, 0)
    return Uniforms(
      transform: simd_float4x4(transform),
      eye: SIMD4(SIMD3<Float>(SIMD3(eye.x, eye.y, eye.z) / eye.w), tint.isNight ? 1 : 0),
      tint: SIMD4(tint.color, tint.grey),
      lower: SIMD4(SIMD3<Float>(lower), clarity),
      upper: SIMD4(SIMD3<Float>(upper), 0)
    )
  }

  // MARK: - Shaders

  /// Compiled when the layer is added; a `.metal` file would need Xcode's separate Metal toolchain.
  private static let shaders = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms { float4x4 transform; float4 eye; float4 tint; float4 lower; float4 upper; };
    struct Surface { float3 color; float opacity; int kind; int isGlass; int hasVertexColors; int hasTexture; };
    enum Kind { lit, finished, furniture, lamp, glow };

    struct Vertex {
      float3 position [[attribute(0)]];
      float3 normal [[attribute(1)]];
      float3 color [[attribute(2)]];
      float2 st [[attribute(3)]];
      // By day, by night.
      float2 red [[attribute(4)]];
      float2 green [[attribute(5)]];
      float2 blue [[attribute(6)]];
    };
    struct Fragment {
      float4 position [[position, invariant]];
      float3 at;
      float3 normal;
      float4 color;
      float2 st;
    };

    constant uint furnitureColors[19] = {
      0xE8E2D2, 0xC1C1B5, 0xD4CEC1, 0xC29669, 0x876648, 0x53616A, 0xF1E8CB, 0x607E99, 0x337978, 0x9CB6A5,
      0xBC8C67, 0xAC7058, 0x384957, 0x527387, 0x557690, 0xC9D6D5, 0xC1A066, 0xFFE7BA, 0xD8AD78
    };

    static float4 color(Vertex in, constant Surface &surface, bool isNight) {
      float3 light = isNight ? float3(in.red.y, in.green.y, in.blue.y) : float3(in.red.x, in.green.x, in.blue.x);
      if (surface.kind == finished) return float4(light, saturate(in.st.x));
      if (surface.kind == glow) return float4(light, isNight ? saturate(in.st.x) : 0);
      // Below -32, a surface of any kind has a finished colour for the day, and its opacity there.
      if (in.st.x < -31.5 && !isNight) return float4(light, saturate(-in.st.x - 32));

      float3 base = surface.hasVertexColors ? in.color : surface.color;
      if (surface.kind == furniture) {
        base = unpack_unorm4x8_to_float(furnitureColors[clamp(int(in.st.x * 19), 0, 18)]).zyx;
      } else if (surface.kind == lamp && isNight) {
        return float4(1, 0.87, 0.65, 1);
      }
      // Narrow gaps are never pitch black by day.
      if (!isNight) light = max(light, 0.35);
      return float4(base * pow(2.5 * light * light, 1 / 2.2), surface.opacity * (isNight ? 0.7 : 1));
    }

    vertex Fragment landmarkVertex(Vertex in [[stage_in]],
                                   constant Uniforms &u [[buffer(1)]],
                                   constant Surface &surface [[buffer(2)]]) {
      Fragment out;
      out.position = u.transform * float4(in.position, 1);
      // Divided by the distance, so nearer is greater. Where surfaces touch, glass is in front and rooms behind.
      out.position.z = 1 + 3e-6 * (surface.isGlass ? 2 : surface.kind == furniture ? 0 : 1);
      out.at = in.position;
      out.normal = in.normal;
      out.color = color(in, surface, u.eye.w > 0.5);
      out.st = in.st;
      return out;
    }

    fragment float4 landmarkFragment(Fragment in [[stage_in]],
                                     constant Uniforms &u [[buffer(1)]],
                                     constant Surface &surface [[buffer(2)]],
                                     texture2d<float> image [[texture(0)]]) {
      constexpr sampler smooth(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(4));
      float4 color = in.color;
      if (surface.hasTexture) color.rgb *= image.sample(smooth, in.st).rgb;
      if (surface.isGlass && surface.kind != glow) {
        // The sky in it, most of all at a grazing angle.
        float3 ray = normalize(u.eye.xyz - in.at), normal = normalize(in.normal);
        float rim = pow(1 - saturate(abs(dot(ray, normal))), 4);
        float sky = smoothstep(-0.14, 0.36, reflect(-ray, normal).y);
        float3 skyColor = float3(0.58, 0.7, 0.83) * (u.eye.w > 0.5 ? 0.3 : 1);
        color.rgb = mix(color.rgb, skyColor, (0.04 + 0.22 * rim) * sky);
        color.a = mix(1, mix(color.a, 0.96, rim), u.lower.w);
      }
      if (!surface.isGlass) color.a = 1;
      color.rgb = mix(color.rgb, float3(dot(color.rgb, float3(0.299, 0.587, 0.114))), u.tint.w) * u.tint.rgb;
      return saturate(color);
    }

    // The box around a model, at a depth of its own.
    vertex float4 clearVertex(uint id [[vertex_id]], constant Uniforms &u [[buffer(1)]]) {
      const int corners[36] = {0,1,3, 0,3,2, 4,5,7, 4,7,6, 0,1,5, 0,5,4, 2,3,7, 2,7,6, 0,2,6, 0,6,4, 1,3,7, 1,7,5};
      int corner = corners[id];
      float3 at = select(u.lower.xyz, u.upper.xyz, bool3(corner & 1, corner & 2, corner & 4));
      float4 position = u.transform * float4(at, 1);
      position.z = u.upper.w * position.w;
      return position;
    }
    """
}

private extension simd_double4x4 {
  init(_ m: MLNMatrix4) {
    self.init(columns: (
      SIMD4(m.m00, m.m01, m.m02, m.m03),
      SIMD4(m.m10, m.m11, m.m12, m.m13),
      SIMD4(m.m20, m.m21, m.m22, m.m23),
      SIMD4(m.m30, m.m31, m.m32, m.m33)
    ))
  }
}

private extension simd_float4x4 {
  init(_ m: simd_double4x4) {
    self.init(columns: (SIMD4(m.columns.0), SIMD4(m.columns.1), SIMD4(m.columns.2), SIMD4(m.columns.3)))
  }
}
