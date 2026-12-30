//
//  CampusLandmarkModel.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import MetalKit
import ModelIO
import os
import simd

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// A landmark's USDZ, ready to draw. In metres: x east, y up, z south.
///
/// The files carry more than USD has names for, in texture coordinates: `st1` to `st3` are the red,
/// green and blue light on the surface, by day in x and by night in y.
struct CampusLandmarkModel: @unchecked Sendable {
  struct Part {
    let mesh: MTKMesh
    var surface: Surface
    /// Drawn after everything else, and seen through.
    var isGlass: Bool { surface.isGlass != 0 }
    /// Only seen through glass.
    var isInside: Bool { surface.kind == .furniture || surface.kind == .lamp }
  }

  /// Laid out as the shaders read it.
  struct Surface {
    enum Kind: Int32 {
      /// Its colour, under the light on it.
      case lit
      /// Windows and signs: the "light" is the finished colour, and `st` the opacity.
      case finished
      /// `st` picks one of the colours all rooms share.
      case furniture
      case lamp
      /// The light of a sign on the wall behind it, at night.
      case glow
    }

    var color: SIMD3<Float>
    var opacity: Float
    var kind: Kind
    var isGlass: Int32
    var hasVertexColors: Int32
    var hasTexture: Int32
  }

  let parts: [Part]
  /// No model has more than one.
  let texture: (any MTLTexture)?
  let lower: SIMD3<Float>
  let upper: SIMD3<Float>

  init?(contentsOf url: URL, device: any MTLDevice) {
    let asset = MDLAsset(url: url, vertexDescriptor: nil, bufferAllocator: MTKMeshBufferAllocator(device: device))
    asset.loadTextures()
    var texture: (any MTLTexture)?
    let parts = (asset.childObjects(of: MDLMesh.self) as? [MDLMesh] ?? []).compactMap { mesh -> Part? in
      let color = (mesh.submeshes?.firstObject as? MDLSubmesh)?.material?.property(with: .baseColor)
      if texture == nil, color?.type == .texture, let image = color?.textureSamplerValue?.texture {
        // Colours are used as they are written, like those of the vertices.
        texture = try? MTKTextureLoader(device: device).newTexture(
          texture: image,
          options: [.generateMipmaps: true, .SRGB: false, .origin: MTKTextureLoader.Origin.bottomLeft]
        )
      }
      let surface = Self.surface(of: mesh, color: color)
      mesh.vertexDescriptor = Self.vertexDescriptor
      guard let mesh = try? MTKMesh(mesh: mesh, device: device) else { return nil }
      return Part(mesh: mesh, surface: surface)
    }
    guard !parts.isEmpty else {
      logger.error("Unreadable landmark: \(url.lastPathComponent, privacy: .public)")
      return nil
    }
    self.parts = parts
    self.texture = texture
    lower = asset.boundingBox.minBounds
    upper = asset.boundingBox.maxBounds
  }

  /// The models name their materials for what they are.
  private static func surface(of mesh: MDLMesh, color: MDLMaterialProperty?) -> Surface {
    let material = (mesh.submeshes?.firstObject as? MDLSubmesh)?.material
    let kind: Surface.Kind = switch mesh.name {
    case "sign_glow_glass": .glow
    case let name where name.hasPrefix("facade_"): .finished
    case "interior_lamps": .lamp
    case let name where name.hasPrefix("interior_"): .furniture
    default: .lit
    }
    let isGlass = mesh.name.localizedCaseInsensitiveContains("glass")
      || mesh.name == "skylight_dark" || mesh.name == "canopy_glazing"
    let opacity = material?.property(with: .opacity).flatMap { $0.type == .float ? $0.floatValue : nil } ?? 1
    return Surface(
      color: color?.type == .float3 ? color?.float3Value ?? .one : .one,
      // Some of the glass doesn't say.
      opacity: isGlass && opacity == 1 ? 0.55 : opacity,
      kind: kind,
      isGlass: isGlass ? 1 : 0,
      hasVertexColors: mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeColor) == nil ? 0 : 1,
      hasTexture: color?.type == .texture ? 1 : 0
    )
  }

  static var vertexDescriptor: MDLVertexDescriptor {
    let descriptor = MDLVertexDescriptor()
    let attributes: [(name: String, format: MDLVertexFormat, size: Int)] = [
      (MDLVertexAttributePosition, .float3, 12),
      (MDLVertexAttributeNormal, .half4, 8),
      (MDLVertexAttributeColor, .half4, 8),
      (MDLVertexAttributeTextureCoordinate, .float2, 8),
      (MDLVertexAttributeTextureCoordinate + "1", .half2, 4),
      (MDLVertexAttributeTextureCoordinate + "2", .half2, 4),
      (MDLVertexAttributeTextureCoordinate + "3", .half2, 4)
    ]
    var offset = 0
    for (index, attribute) in attributes.enumerated() {
      descriptor.attributes[index] = MDLVertexAttribute(name: attribute.name, format: attribute.format, offset: offset, bufferIndex: 0)
      offset += attribute.size
    }
    descriptor.layouts[0] = MDLVertexBufferLayout(stride: offset)
    return descriptor
  }
}
