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
/// around its models, draws the plain buildings into it once more, sorts the models out against those
/// and among themselves, and clears it again for the layers above.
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

  /// A landmark and what it is drawn with. Textures that aren't there yet are done without.
  struct Model {
    let landmark: CampusLandmark
    let model: CampusLandmarkModel
    let light, windows, floors: (any MTLTexture)?
  }

  var models: [Model] = []
  /// The textures of brick, stone and the like, by name.
  var materials: [String: any MTLTexture] = [:]
  /// What can stand in front of them.
  var plainBuildings: CampusPlainBuildings.Mesh?

  var isNight: Bool { tint.isNight }
  private let tint: Tint
  private let minimumZoom: Double
  private var pipelines: Pipelines?

  private struct Pipelines {
    let solid, glass, depth, screenDepth, clear, building: any MTLRenderPipelineState
    let nearest, same, always: any MTLDepthStencilState
    let sampler: any MTLSamplerState
    /// For a part without a texture, and for a landmark without light in its windows.
    let white, unlit: any MTLTexture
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
    materials = [:]
    plainBuildings = nil
    pipelines = nil
  }

  private static func makePipelines(device: any MTLDevice, colorFormat: MTLPixelFormat, sampleCount: Int) throws -> Pipelines? {
    let options = MTLCompileOptions()
    // Everything is drawn twice, and has to land on the same depth.
    options.preserveInvariance = true
    let library = try device.makeLibrary(source: shaders, options: options)

    func pipeline(vertex: String, fragment: String?, blends: Bool = false) throws -> any MTLRenderPipelineState {
      let descriptor = MTLRenderPipelineDescriptor()
      descriptor.vertexFunction = library.makeFunction(name: vertex)
      descriptor.fragmentFunction = fragment.flatMap(library.makeFunction)
      if vertex == "landmarkVertex" {
        descriptor.vertexDescriptor = CampusLandmarkModel.vertexDescriptor
      }
      descriptor.rasterSampleCount = sampleCount
      descriptor.depthAttachmentPixelFormat = .depth32Float_stencil8
      descriptor.stencilAttachmentPixelFormat = .depth32Float_stencil8
      let color = descriptor.colorAttachments[0]
      color?.pixelFormat = colorFormat
      if fragment != "landmarkFragment" { color?.writeMask = [] }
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

    let sampling = MTLSamplerDescriptor()
    (sampling.minFilter, sampling.magFilter, sampling.mipFilter) = (.linear, .linear, .linear)
    (sampling.sAddressMode, sampling.tAddressMode) = (.repeat, .repeat)
    let pixel = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
    let voxel = MTLTextureDescriptor()
    (voxel.textureType, voxel.pixelFormat) = (.type3D, .r8Unorm)
    // Nearer is greater here, which keeps thin details apart at any distance.
    guard let nearest = depth(.greater, writes: true), let same = depth(.greaterEqual, writes: false),
          let always = depth(.always, writes: true), let sampler = device.makeSamplerState(descriptor: sampling),
          let white = device.makeTexture(descriptor: pixel), let unlit = device.makeTexture(descriptor: voxel) else { return nil }
    white.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 255, count: 4), bytesPerRow: 4)
    unlit.replace(region: MTLRegionMake3D(0, 0, 0, 1, 1, 1), mipmapLevel: 0, slice: 0, withBytes: [UInt8(0)], bytesPerRow: 1, bytesPerImage: 1)

    return Pipelines(
      solid: try pipeline(vertex: "landmarkVertex", fragment: "landmarkFragment"),
      glass: try pipeline(vertex: "landmarkVertex", fragment: "landmarkFragment", blends: true),
      depth: try pipeline(vertex: "landmarkVertex", fragment: nil),
      screenDepth: try pipeline(vertex: "landmarkVertex", fragment: "screenDepthFragment"),
      clear: try pipeline(vertex: "clearVertex", fragment: nil),
      building: try pipeline(vertex: "buildingVertex", fragment: nil),
      nearest: nearest, same: same, always: always, sampler: sampler, white: white, unlit: unlit
    )
  }

  // MARK: - Drawing

  /// Laid out as the shaders read it.
  private struct Uniforms {
    var transform: simd_float4x4
    /// From a packed vertex to the model's own coordinates.
    var unpacking: simd_float4x4
    /// The colour, then 1 at night, or 2 to make everything grey before the colour is applied.
    var tint: SIMD4<Float>
    /// Unused, the kind of surface, how much detail, its sheen.
    var flags = SIMD4<Float>.zero
    /// The camera among the model's own coordinates, then 1 at night.
    var eye: SIMD4<Float>
    /// The colour, then the look.
    var base = SIMD4<Float>.zero
    /// The lower corner of what the light is stretched over, then whether light is baked in and it is a shell.
    var lower: SIMD4<Float>
    /// One over its size, then whether there is light in the windows and the finish.
    var inverseSize: SIMD4<Float>
    var floors: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
  }

  private struct Box {
    var transform: simd_float4x4
    var lower: SIMD4<Float>
    /// The upper corner, then the depth to clear to.
    var upper: SIMD4<Float>
  }

  private struct Ground {
    var transform: simd_float4x4
    /// The depth to draw at, or less than 0 for their own.
    var depth: SIMD4<Float>
  }

  /// A landmark in sight.
  private struct Placed {
    let model: Model
    let uniforms: Uniforms
    let box: Box
    /// How far its rooms show through the glass, 0 to 1. From afar they are too small to see, and are half of
    /// all there is to draw.
    let clarity: Float
    /// Its larger side on screen, in points.
    let extent: Float
    let pointsPerUnit: Float
  }

  /// These have no openings to see a back face through.
  private static let sculptures: Set = ["GATE", "SEOKRIM", "SAENGSAENGI"]

  override func draw(in mapView: MLNMapView, with context: MLNStyleLayerDrawingContext) {
    guard let encoder = renderEncoder else { return }
    // MapLibre's buildings leave culling on, and it takes for granted that a custom layer turned it off.
    // With nothing to draw here either, or every icon and letter above loses half of itself.
    encoder.setCullMode(.none)
    guard context.zoomLevel > minimumZoom, !models.isEmpty, let pipelines else { return }

    let projection = simd_double4x4(context.projectionMatrix)
    let visible = models.compactMap { place($0, projection: projection, zoom: context.zoomLevel, size: context.size) }
    guard !visible.isEmpty else { return }

    func clear(to depth: Float) {
      encoder.setRenderPipelineState(pipelines.clear)
      encoder.setDepthStencilState(pipelines.always)
      for item in visible {
        var box = item.box
        box.upper.w = depth
        encoder.setVertexBytes(&box, length: MemoryLayout<Box>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 36)
      }
    }

    func drawPlainBuildings(at depth: Float? = nil) {
      guard let plainBuildings else { return }
      var ground = Ground(transform: ground(projection: projection, zoom: context.zoomLevel), depth: [depth ?? -1, 0, 0, 0])
      encoder.setRenderPipelineState(pipelines.building)
      encoder.setDepthStencilState(depth == nil ? pipelines.nearest : pipelines.always)
      encoder.setVertexBuffer(plainBuildings.vertices, offset: 0, index: 0)
      encoder.setVertexBytes(&ground, length: MemoryLayout<Ground>.stride, index: 1)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: plainBuildings.count)
    }

    func draw(glass: Bool, inColor: Bool) {
      let pipeline = inColor ? (glass ? pipelines.glass : pipelines.solid) : pipelines.depth
      encoder.setRenderPipelineState(pipeline)
      encoder.setDepthStencilState(inColor ? pipelines.same : pipelines.nearest)
      for item in visible {
        encoder.setCullMode(Self.sculptures.contains(item.model.landmark.id) ? .back : .none)
        if inColor {
          encoder.setFragmentTexture(item.model.windows ?? pipelines.unlit, index: 2)
          encoder.setFragmentTexture(item.model.light, index: 3)
          encoder.setFragmentTexture(item.model.floors, index: 7)
        }
        for part in item.model.model.parts where part.surface.isGlass == glass {
          let surface = part.surface
          // Nor is anything smaller than a point worth drawing.
          guard item.clarity > 0 || !surface.isInside, surface.size * item.pointsPerUnit >= 1 else { continue }
          let relief = surface.isCarved ? item.model.model.normalMap : surface.material.flatMap { materials[$0] }
          var uniforms = item.uniforms
          uniforms.flags = [
            0, surface.isGlass ? 1 : surface.isLamp ? 3 : surface.isInside ? 2 : 0,
            surface.isGlass ? item.clarity : relief != nil && item.extent >= 64 ? 1 : 0, surface.sheen
          ]
          uniforms.base = SIMD4(surface.color, surface.look.rawValue)
          uniforms.lower.w = (surface.hasBakedLight ? 1 : 0) + (surface.isShell ? 2 : 0)
          uniforms.inverseSize.w = (item.model.windows == nil ? 0 : 1) + 2 * surface.finish
          encoder.setVertexBuffer(part.vertices, offset: 0, index: 0)
          encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
          encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
          if inColor {
            let image = (surface.isInside ? materials[CampusLandmarkTexture.paletteName] : surface.isTextured ? item.model.model.texture : nil)
              ?? pipelines.white
            encoder.setFragmentTexture(image, index: 0)
            encoder.setFragmentTexture(relief ?? image, index: 1)
            encoder.setFragmentTexture(surface.material.flatMap { materials[$0 + "-finish"] }, index: 4)
            encoder.setFragmentTexture(surface.isInside ? materials["carpet-finish"] : nil, index: 5)
            encoder.setFragmentTexture(surface.isInside ? materials["wood-finish"] : nil, index: 6)
          }
          // The brick screen has holes that only its fragments know of.
          let isPerforated = !inColor && surface.finish == 8
          if isPerforated { encoder.setRenderPipelineState(pipelines.screenDepth) }
          encoder.drawIndexedPrimitives(
            type: .triangle, indexCount: part.indexCount, indexType: part.indexType, indexBuffer: part.indices, indexBufferOffset: 0
          )
          if isPerforated { encoder.setRenderPipelineState(pipeline) }
        }
      }
      encoder.setCullMode(.none)
    }

    encoder.setFrontFacing(.counterClockwise)
    encoder.setFragmentSamplerState(pipelines.sampler, index: 0)
    clear(to: 0)
    drawPlainBuildings()
    draw(glass: false, inColor: false)
    draw(glass: false, inColor: true)
    // Only the nearest pane shows, so that they need no sorting. One lying flat on a wall wins over it.
    encoder.setDepthBias(2, slopeScale: 1, clamp: 0)
    draw(glass: true, inColor: false)
    draw(glass: true, inColor: true)
    encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
    clear(to: 1)
    drawPlainBuildings(at: 1)
    encoder.setFrontFacing(.clockwise)
  }

  /// How much of its height everything has: the plain buildings rise from the ground as they appear.
  private func growth(at zoom: Double) -> Double {
    min((zoom - minimumZoom) / 0.4, 1)
  }

  /// From `CampusPlainBuildings`' metres to the screen.
  private func ground(projection: simd_double4x4, zoom: Double) -> simd_float4x4 {
    let worldSize = 512 * pow(2, zoom)
    let scale = worldSize / CampusPlainBuildings.metresPerWorld
    let origin = CampusPlainBuildings.origin * worldSize
    return simd_float4x4(projection * simd_double4x4(columns: (
      SIMD4(scale, 0, 0, 0), SIMD4(0, scale, 0, 0), SIMD4(0, 0, growth(at: zoom), 0), SIMD4(origin.x, origin.y, 0, 1)
    )))
  }

  /// Nil for a landmark out of sight. In double precision: the world is 10^8 points wide up close.
  private func place(_ item: Model, projection: simd_double4x4, zoom: Double, size: CGSize) -> Placed? {
    let (landmark, model) = (item.landmark, item.model)
    // MapLibre's world is Web Mercator, 512 points wide at zoom 0: x east, y south, z up in metres.
    let worldSize = 512 * pow(2, zoom)
    let latitude = landmark.latitude * .pi / 180
    let x = (landmark.longitude + 180) / 360 * worldSize
    let y = (0.5 - log((1 + sin(latitude)) / (1 - sin(latitude))) / (4 * .pi)) * worldSize
    let pointsPerMetre = worldSize / (40_075_016.686 * cos(latitude)) * landmark.scale
    let height = landmark.scale * growth(at: zoom)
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

    // One that reaches behind the camera counts as large.
    var extent = Double.infinity
    if corners.allSatisfy({ $0.w > 1e-9 }) {
      let points = corners.map { SIMD2($0.x, $0.y) / $0.w * SIMD2(size.width, size.height) / 2 }
      let across = points.reduce(points[0], simd_max) - points.reduce(points[0], simd_min)
      extent = max(across.x, across.y)
    }
    guard extent >= 1.5 else { return nil }

    var unpacking = simd_double4x4(diagonal: SIMD4(SIMD3(repeating: Double(model.extent)), 1))
    unpacking.columns.3 = SIMD4(SIMD3(model.origin), 1)
    let eye = transform.inverse * SIMD4(0, 0, 1, 0)
    // Without light of its own there is nothing to stretch, but the shader still asks where things are.
    let bounds = landmark.light?.bounds ?? (0..<3).map { Double(model.lower[$0])...Double(model.upper[$0]) }
    let size = bounds.map { Float(1 / max($0.upperBound - $0.lowerBound, 0.001)) }
    var levels = [Float](repeating: -1000, count: 12)
    for (index, level) in (landmark.light?.floors?.levels ?? []).prefix(12).enumerated() { levels[index] = Float(level) }
    return Placed(
      model: item,
      uniforms: Uniforms(
        transform: simd_float4x4(transform * unpacking),
        unpacking: simd_float4x4(unpacking),
        tint: SIMD4(tint.color, tint.grey > 0 ? 2 : tint.isNight ? 1 : 0),
        eye: SIMD4(SIMD3<Float>(SIMD3(eye.x, eye.y, eye.z) / eye.w), tint.isNight ? 1 : 0),
        lower: SIMD4(Float(bounds[0].lowerBound), Float(bounds[1].lowerBound), Float(bounds[2].lowerBound), 0),
        inverseSize: SIMD4(size[0], size[1], size[2], 0),
        floors: (
          SIMD4(levels[0], levels[1], levels[2], levels[3]), SIMD4(levels[4], levels[5], levels[6], levels[7]),
          SIMD4(levels[8], levels[9], levels[10], levels[11])
        )
      ),
      box: Box(transform: simd_float4x4(transform), lower: SIMD4(SIMD3<Float>(lower), 0), upper: SIMD4(SIMD3<Float>(upper), 0)),
      clarity: Float(min(max((zoom - 16.2) / 1.25, 0), 1, max((extent - 60) / 60, 0))),
      extent: Float(extent),
      pointsPerUnit: Float(extent / simd_length(SIMD3<Double>(model.upper - model.lower)))
    )
  }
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
