//
//  CampusLandmarkTexture.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Compression
import Metal
import MetalKit
import os
import BuddyDomain

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// A file landmarks are drawn with besides their models, and how it is read.
enum CampusLandmarkTexture {
  /// Nothing writes to it once it is read.
  struct Loaded: @unchecked Sendable {
    let texture: any MTLTexture
  }

  case material(URL)
  /// A table of colours rather than a picture.
  case palette(URL)
  case light(URL)
  case windows(URL)
  case floors(CampusLandmark.Floors)

  static let paletteName = "interior-palette"

  var url: URL {
    switch self {
    case .material(let url), .palette(let url), .light(let url), .windows(let url): url
    case .floors(let floors): floors.url
    }
  }

  /// All that `landmark` is drawn with. The light of the other appearance isn't: it takes a hundred megabytes.
  static func all(of landmark: CampusLandmark, isNight: Bool) -> [Self] {
    let light = landmark.light
    return [
      (isNight ? light?.night : light?.day).map(Self.light),
      light?.windows.map(Self.windows),
      light?.floors.map(Self.floors)
    ].compactMap { $0 } + landmark.materials.map { name, url in name == paletteName ? .palette(url) : .material(url) }
  }

  // MARK: - Reading

  /// Colours are used as they are written, like those of the vertices.
  static var picture: [MTKTextureLoader.Option: Any] {
    [.generateMipmaps: true, .SRGB: false, .origin: MTKTextureLoader.Origin.bottomLeft]
  }

  /// Never with the loader's blocking methods: a few at once take every thread Swift has, and the loader
  /// then waits for one too.
  func load(device: any MTLDevice) async -> Loaded? {
    do {
      return try await read(device: device).map(Loaded.init)
    } catch {
      logger.error("Unreadable \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }

  private func read(device: any MTLDevice) async throws -> (any MTLTexture)? {
    let loader = MTKTextureLoader(device: device)
    switch self {
    case .material(let url):
      return try await loader.newTexture(URL: url, options: Self.picture)
    case .palette(let url):
      return try await loader.newTexture(URL: url, options: [.SRGB: false])
    case .light(let url):
      return try await loader.newTexture(URL: url, options: [.SRGB: false, .origin: MTKTextureLoader.Origin.bottomLeft])
    case .windows(let url):
      return try Self.volume(at: url, type: .type3D, width: 96, height: 32, count: 96, device: device)
    case .floors(let floors):
      guard (1...12).contains(floors.levels.count), (1...2048).contains(floors.size) else { throw CocoaError(.fileReadCorruptFile) }
      return try Self.volume(
        at: floors.url, type: .type2DArray, width: floors.size, height: floors.size, count: floors.levels.count, device: device
      )
    }
  }

  /// Slices of one byte a texel, deflated.
  private static func volume(
    at url: URL, type: MTLTextureType, width: Int, height: Int, count: Int, device: any MTLDevice
  ) throws -> (any MTLTexture)? {
    let packed = try Data(contentsOf: url)
    let size = width * height * count
    var texels = [UInt8](repeating: 0, count: size + 1)
    let read = packed.withUnsafeBytes { bytes in
      bytes.bindMemory(to: UInt8.self).baseAddress.map {
        compression_decode_buffer(&texels, size + 1, $0, bytes.count, nil, COMPRESSION_ZLIB)
      }
    }
    guard read == size else { throw CocoaError(.fileReadCorruptFile) }

    let descriptor = MTLTextureDescriptor()
    descriptor.textureType = type
    descriptor.pixelFormat = .r8Unorm
    descriptor.width = width
    descriptor.height = height
    if type == .type3D { descriptor.depth = count } else { descriptor.arrayLength = count }
    let texture = device.makeTexture(descriptor: descriptor)
    texels.withUnsafeBytes { bytes in
      for slice in 0..<count {
        texture?.replace(
          region: type == .type3D ? MTLRegionMake3D(0, 0, slice, width, height, 1) : MTLRegionMake2D(0, 0, width, height),
          mipmapLevel: 0, slice: type == .type3D ? 0 : slice,
          withBytes: bytes.baseAddress! + slice * width * height, bytesPerRow: width, bytesPerImage: width * height
        )
      }
    }
    return texture
  }
}
