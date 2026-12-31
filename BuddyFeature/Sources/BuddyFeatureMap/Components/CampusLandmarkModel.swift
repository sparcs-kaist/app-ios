//
//  CampusLandmarkModel.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Compression
import Metal
import MetalKit
import os
import simd

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// A landmark's packed model (`.lmk`) in GPU memory.
///
/// The file is "LMK1", the length of a JSON header, the header, then an LZFSE blob for each mesh and any
/// textures as they were. It is made by buddy-map-models' converter, and Buddy Map Admin reads it too.
/// Nothing writes to its buffers and textures once it is read.
struct CampusLandmarkModel: @unchecked Sendable {
  struct Part {
    let vertices: any MTLBuffer
    let indices: any MTLBuffer
    let indexCount: Int
    let indexType: MTLIndexType
    let surface: CampusLandmarkSurface
  }

  let parts: [Part]
  /// No model has more than one.
  let texture: (any MTLTexture)?
  let normalMap: (any MTLTexture)?
  /// A vertex is at `origin` + its position × `extent`.
  let origin: SIMD3<Float>
  let extent: Float
  let lower: SIMD3<Float>
  let upper: SIMD3<Float>

  init?(contentsOf url: URL, id: String, device: any MTLDevice) async {
    do {
      try await self.init(data: Data(contentsOf: url, options: .mappedIfSafe), id: id, device: device)
    } catch {
      logger.error("Unreadable landmark \(id, privacy: .public): \(String(describing: error), privacy: .public)")
      return nil
    }
  }

  // MARK: - File

  enum FileError: Error {
    case notPacked, cutShort, damaged(mesh: String), outOfMemory
  }

  struct Header: Decodable {
    struct Blob: Decodable {
      let offset: Int
      let length: Int
    }

    struct Mesh: Decodable {
      let name: String
      let sub: String
      let material: String?
      /// 0 for a material without a colour, 1 for one with, 2 for the model's texture.
      let baseType: Int
      let colour: [Float]
      let coloured: Bool
      let hasBake: Bool
      /// Corner to corner.
      let size: Float
      let vertices: Int
      let indices: Int
      /// 32-bit indices.
      let wide: Bool
      let blob: Blob
    }

    let low: [Float]
    let extent: Float
    let meshes: [Mesh]
    let texture: Blob?
    let normalMap: Blob?
  }

  /// Vertices as the GPU reads them.
  static let stride = 32
  /// More than any phone could draw: a damaged header can't ask for all of its memory.
  private static let maximumCount = 1 << 24

  private init(data: Data, id: String, device: any MTLDevice) async throws {
    guard data.count >= 8, data.prefix(4) == Data("LMK1".utf8) else { throw FileError.notPacked }
    let length = data.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self))) }
    let start = 8 + length
    guard start <= data.count else { throw FileError.cutShort }
    let header = try JSONDecoder().decode(Header.self, from: data.subdata(in: 8..<start))
    guard header.low.count == 3, header.extent > 0, !header.meshes.isEmpty else { throw FileError.notPacked }

    func range(of blob: Header.Blob) throws -> Range<Int> {
      guard blob.offset >= 0, blob.length > 0, blob.offset <= data.count, blob.length <= data.count,
            start + blob.offset + blob.length <= data.count else { throw FileError.cutShort }
      return start + blob.offset..<start + blob.offset + blob.length
    }

    func texture(_ blob: Header.Blob?) async throws -> (any MTLTexture)? {
      guard let blob else { return nil }
      let image = try data.subdata(in: range(of: blob))
      return try await MTKTextureLoader(device: device).newTexture(data: image, options: CampusLandmarkTexture.picture)
    }

    let jobs = try header.meshes.map { mesh in
      guard (1...Self.maximumCount).contains(mesh.vertices), (3...Self.maximumCount).contains(mesh.indices),
            mesh.indices.isMultiple(of: 3), mesh.wide || mesh.vertices <= 65536 else { throw FileError.damaged(mesh: mesh.name) }
      return (mesh: mesh, range: try range(of: mesh.blob))
    }
    // Largest first, so that no core is left with a large one at the end.
    let order = jobs.indices.sorted { jobs[$0].mesh.vertices > jobs[$1].mesh.vertices }
    let unpacked = OSAllocatedUnfairLock(initialState: [Int: Result<Unpacked, any Error>]())
    DispatchQueue.concurrentPerform(iterations: order.count) { turn in
      let (mesh, range) = jobs[order[turn]]
      let result = Result { try Self.unpack(mesh, data[range], device: device) }
      unpacked.withLock { $0[order[turn]] = result }
    }

    let surfaces = CampusLandmarkSurface.surfaces(of: header, id: id)
    let meshes = try unpacked.withLock { found in try jobs.indices.map { try found[$0]!.get() } }
    let low = SIMD3(header.low[0], header.low[1], header.low[2])
    parts = zip(jobs, zip(meshes, surfaces)).map { job, part in
      Part(
        vertices: part.0.vertices, indices: part.0.indices, indexCount: job.mesh.indices,
        indexType: job.mesh.wide ? .uint32 : .uint16, surface: part.1
      )
    }
    self.texture = try await texture(header.texture)
    self.normalMap = try await texture(header.normalMap)
    origin = low
    extent = header.extent
    let scale = header.extent / 65535
    lower = low + scale * SIMD3<Float>(meshes.reduce(SIMD3(repeating: .max)) { simd_min($0, $1.lower) })
    upper = low + scale * SIMD3<Float>(meshes.reduce(.zero) { simd_max($0, $1.upper) })
  }

  // MARK: - Unpacking

  /// Its buffers are only read once unpacked.
  private struct Unpacked: @unchecked Sendable {
    let vertices: any MTLBuffer
    let indices: any MTLBuffer
    var lower: SIMD3<UInt32>
    var upper: SIMD3<UInt32>
  }

  /// Two-byte lanes: the position's x, y and z, and the light's coordinates. Every other byte is a lane of its own.
  private static let wideLanes = [0, 2, 4, 28, 30]
  private static let byteLanes = 6..<28

  /// A mesh is stored lane by lane, as the change from the vertex before, which packs far tighter.
  private static func unpack(_ mesh: Header.Mesh, _ packed: Data, device: any MTLDevice) throws -> Unpacked {
    let (n, m) = (mesh.vertices, mesh.indices)
    guard let vertices = device.makeBuffer(length: n * stride, options: .storageModeShared),
          let indices = device.makeBuffer(length: m * (mesh.wide ? 4 : 2), options: .storageModeShared) else { throw FileError.outOfMemory }
    let size = n * stride + m * 3
    // One more byte tells a longer file from a whole one.
    let raw = UnsafeMutablePointer<UInt8>.allocate(capacity: size + 1)
    defer { raw.deallocate() }
    let count = packed.withUnsafeBytes {
      compression_decode_buffer(raw, size + 1, $0.bindMemory(to: UInt8.self).baseAddress!, $0.count, nil, COMPRESSION_LZFSE)
    }
    guard count == size else { throw FileError.damaged(mesh: mesh.name) }

    let output = vertices.contents()
    var lower = SIMD3<UInt32>(repeating: .max), upper = SIMD3<UInt32>.zero
    var lane = UnsafePointer(raw)
    for (number, offset) in wideLanes.enumerated() {
      var last: UInt16 = 0, least: UInt16 = .max, most: UInt16 = 0
      for i in 0..<n {
        let change = UInt16(lane[i]) | UInt16(lane[n + i]) << 8
        last &+= (change >> 1) ^ (0 &- (change & 1))
        output.storeBytes(of: last, toByteOffset: i * stride + offset, as: UInt16.self)
        least = min(least, last)
        most = max(most, last)
      }
      if number < 3 {
        lower[number] = UInt32(least)
        upper[number] = UInt32(most)
      }
      lane += 2 * n
    }
    for offset in byteLanes {
      var last: UInt8 = 0
      for i in 0..<n {
        last &+= lane[i]
        output.storeBytes(of: last, toByteOffset: i * stride + offset, as: UInt8.self)
      }
      lane += n
    }

    // Counted back from the first vertex not used before.
    var next: UInt32 = 0
    for i in 0..<m {
      let back = UInt32(lane[i]) | UInt32(lane[m + i]) << 8 | UInt32(lane[2 * m + i]) << 16
      guard back <= next, next - back < n else { throw FileError.damaged(mesh: mesh.name) }
      if mesh.wide {
        indices.contents().storeBytes(of: next - back, toByteOffset: i * 4, as: UInt32.self)
      } else {
        indices.contents().storeBytes(of: UInt16(next - back), toByteOffset: i * 2, as: UInt16.self)
      }
      if back == 0 { next += 1 }
    }
    return Unpacked(vertices: vertices, indices: indices, lower: lower, upper: upper)
  }

  /// Where the shader finds each value of a vertex.
  static var vertexDescriptor: MTLVertexDescriptor {
    let descriptor = MTLVertexDescriptor()
    let attributes: [(format: MTLVertexFormat, offset: Int)] = [
      (.ushort3Normalized, 0), (.int1010102Normalized, 12), (.uchar4Normalized, 16), (.float2, 20),
      // Light by day and at night: red, green, blue.
      (.uchar2Normalized, 6), (.uchar2Normalized, 8), (.uchar2Normalized, 10),
      (.ushort2Normalized, 28)
    ]
    for (index, attribute) in attributes.enumerated() {
      descriptor.attributes[index].format = attribute.format
      descriptor.attributes[index].offset = attribute.offset
    }
    descriptor.layouts[0].stride = stride
    return descriptor
  }
}
