//
//  CampusBuildingTiles.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Compression
import CoreLocation
import Foundation

/// Reads the buildings out of the map's tiles, a PMTiles archive of Mapbox vector tiles.
///
/// MapLibre can list them too, but only on the main thread, and only for the tiles in sight.
enum CampusBuildingTiles {
  struct Building {
    /// Its outline, then its courtyards. None repeats its first point.
    let rings: [[CLLocationCoordinate2D]]
    /// Metres.
    let base: Double
    let top: Double
  }

  enum FileError: Error {
    case notPMTiles, unsupported, cutShort
  }

  /// Every building in the most detailed tiles. One on the edge of a tile comes in pieces.
  static func buildings(in url: URL) throws -> [Building] {
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    guard data.count >= 127, data.prefix(7).elementsEqual("PMTiles".utf8), data[7] == 3 else { throw FileError.notPMTiles }
    func number(_ field: Int) throws -> Int {
      let value = (0..<8).reduce(UInt64.zero) { $0 | UInt64(data[8 + field * 8 + $1]) << (8 * UInt64($1)) }
      guard let number = Int(exactly: value) else { throw FileError.cutShort }
      return number
    }
    // Both gzip.
    guard data[97] == 2, data[98] == 2 else { throw FileError.unsupported }
    let zoom = Int(data[101])
    guard zoom < 25 else { throw FileError.unsupported }
    let root = try number(0), rootLength = try number(1), leaves = try number(4), tiles = try number(6)
    // Tiles are numbered from the whole world down.
    let first = (0..<zoom).reduce(0) { $0 + 1 << (2 * $1) }, last = first + 1 << (2 * zoom)

    var buildings: [Building] = []
    func read(directory: Data, depth: Int) throws {
      for entry in try entries(of: directory) {
        if entry.run == 0 {
          guard depth < 4 else { throw FileError.unsupported }
          try read(directory: gunzip(slice(data, leaves, entry.offset, entry.length)), depth: depth + 1)
        } else if entry.tile < last, entry.tile + entry.run > first {
          let tile = try gunzip(slice(data, tiles, entry.offset, entry.length))
          for id in max(entry.tile, first)..<min(entry.tile + entry.run, last) {
            let (x, y) = position(of: id - first, zoom: zoom)
            try append(tile, x: x, y: y, zoom: zoom, to: &buildings)
          }
        }
      }
    }
    try read(directory: gunzip(slice(data, root, 0, rootLength)), depth: 0)
    return buildings
  }

  // MARK: - Archive

  private struct Entry {
    var tile = 0, run = 0, length = 0, offset = 0
  }

  private static func entries(of directory: Data) throws -> [Entry] {
    var reader = Reader(directory)
    let count = try reader.integer()
    // Each takes four bytes or more.
    guard count <= directory.count / 4 else { throw FileError.cutShort }
    var entries = [Entry](repeating: Entry(), count: count)
    var tile = 0
    for index in entries.indices {
      tile = try sum(tile, reader.integer())
      entries[index].tile = tile
    }
    for index in entries.indices { entries[index].run = try reader.integer() }
    for index in entries.indices { entries[index].length = try reader.integer() }
    for index in entries.indices {
      let offset = try reader.integer()
      // 0 for right after the one before.
      if offset > 0 {
        entries[index].offset = offset - 1
      } else if index > 0 {
        entries[index].offset = try sum(entries[index - 1].offset, entries[index - 1].length)
      }
      _ = try sum(entries[index].tile, entries[index].run)
    }
    return entries
  }

  private static func sum(_ a: Int, _ b: Int) throws -> Int {
    let (sum, overflows) = a.addingReportingOverflow(b)
    guard !overflows else { throw FileError.cutShort }
    return sum
  }

  private static func slice(_ data: Data, _ section: Int, _ offset: Int, _ length: Int) throws -> Data {
    let start = try sum(section, offset), end = try sum(start, length)
    guard end <= data.count else { throw FileError.cutShort }
    return data.subdata(in: start..<end)
  }

  private static func gunzip(_ data: Data) throws -> Data {
    // No name or comment follows the header.
    guard data.count > 18, data[0] == 0x1F, data[1] == 0x8B, data[3] == 0 else { throw FileError.unsupported }
    let size = data.suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
    // Deflate can't do better.
    guard size > 0, size / 1032 <= data.count else { throw FileError.cutShort }
    var output = Data(count: size)
    let count = output.withUnsafeMutableBytes { output in
      data.dropFirst(10).withUnsafeBytes { input in
        compression_decode_buffer(
          output.bindMemory(to: UInt8.self).baseAddress!, size,
          input.bindMemory(to: UInt8.self).baseAddress!, input.count, nil, COMPRESSION_ZLIB
        )
      }
    }
    guard count == size else { throw FileError.cutShort }
    return output
  }

  /// Tiles of a zoom level are numbered along a Hilbert curve.
  private static func position(of index: Int, zoom: Int) -> (x: Int, y: Int) {
    var (x, y, rest) = (0, 0, index)
    for level in 0..<zoom {
      let size = 1 << level
      let right = 1 & (rest / 2), down = 1 & (rest ^ right)
      if down == 0 {
        if right == 1 { (x, y) = (size - 1 - x, size - 1 - y) }
        (x, y) = (y, x)
      }
      x += size * right
      y += size * down
      rest /= 4
    }
    return (x, y)
  }

  // MARK: - Tiles

  private static func append(_ tile: Data, x: Int, y: Int, zoom: Int, to buildings: inout [Building]) throws {
    var reader = Reader(tile)
    while let field = try reader.next() {
      guard field.number == 3, case .bytes(let layer) = field.value else { continue }
      var name = "", extent = 4096, keys: [String] = [], values: [Double?] = [], features: [Data] = []
      var fields = Reader(layer)
      while let field = try fields.next() {
        switch (field.number, field.value) {
        case (1, .bytes(let text)): name = String(decoding: text, as: UTF8.self)
        case (2, .bytes(let feature)): features.append(feature)
        case (3, .bytes(let text)): keys.append(String(decoding: text, as: UTF8.self))
        case (4, .bytes(let value)): values.append(try number(in: value))
        case (5, .integer(let size)): extent = Int(clamping: size)
        default: break
        }
      }
      guard name == "building", extent > 0 else { continue }

      let world = Double(extent) * Double(1 << zoom)
      func coordinate(_ point: SIMD2<Int>) -> CLLocationCoordinate2D {
        let east = (Double(x) * Double(extent) + Double(point.x)) / world
        let south = (Double(y) * Double(extent) + Double(point.y)) / world
        return CLLocationCoordinate2D(
          latitude: atan(sinh(.pi * (1 - 2 * south))) * 180 / .pi,
          longitude: east * 360 - 180
        )
      }
      for feature in features {
        var tags: [Int] = [], shape = Data(), isPolygon = false
        var fields = Reader(feature)
        while let field = try fields.next() {
          switch (field.number, field.value) {
          case (2, .bytes(let packed)):
            var packed = Reader(packed)
            while !packed.isAtEnd { tags.append(try packed.integer()) }
          case (3, .integer(let kind)): isPolygon = kind == 3
          case (4, .bytes(let packed)): shape = packed
          default: break
          }
        }
        var base = 0.0, top: Double?, isHidden = false
        for index in stride(from: 0, to: tags.count - 1, by: 2) where keys.indices.contains(tags[index]) {
          let value = values.indices.contains(tags[index + 1]) ? values[tags[index + 1]] : nil
          switch keys[tags[index]] {
          case "render_height": top = value
          case "render_min_height": base = value ?? 0
          // Drawn as its parts instead.
          case "hide_3d": isHidden = true
          default: break
          }
        }
        guard isPolygon, !isHidden, let top, top > base else { continue }
        for polygon in try polygons(in: shape) {
          buildings.append(Building(rings: polygon.map { $0.map(coordinate) }, base: base, top: top))
        }
      }
    }
  }

  /// Nil for one that isn't a number.
  private static func number(in value: Data) throws -> Double? {
    var reader = Reader(value)
    guard let field = try reader.next() else { return nil }
    return switch (field.number, field.value) {
    case (2, .four(let bits)): Double(Float(bitPattern: bits))
    case (3, .eight(let bits)): Double(bitPattern: bits)
    case (4, .integer(let bits)): Double(Int64(bitPattern: bits))
    case (5, .integer(let bits)): Double(bits)
    case (6, .integer(let bits)): Double(zigzag(bits))
    default: nil
    }
  }

  private static func zigzag(_ bits: UInt64) -> Int {
    Int(bits >> 1) ^ -Int(bits & 1)
  }

  /// Each an outline and its courtyards, told apart by which way round they go.
  private static func polygons(in shape: Data) throws -> [[[SIMD2<Int>]]] {
    var polygons: [[[SIMD2<Int>]]] = [], ring: [SIMD2<Int>] = [], cursor = SIMD2<Int>.zero
    var reader = Reader(shape)
    while !reader.isAtEnd {
      let command = try reader.integer()
      switch command & 7 {
      case 1, 2:
        if command & 7 == 1 { ring = [] }
        for _ in 0..<(command >> 3) {
          cursor = cursor &+ SIMD2(zigzag(try reader.varint()), zigzag(try reader.varint()))
          // Nothing reaches far past its tile.
          guard abs(Double(cursor.x)) < 1e6, abs(Double(cursor.y)) < 1e6 else { throw FileError.cutShort }
          ring.append(cursor)
        }
      case 7:
        if ring.count > 1, ring.first == ring.last { ring.removeLast() }
        let area = zip(ring, ring.dropFirst() + ring.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }
        if area > 0 {
          polygons.append([ring])
        } else if area < 0, !polygons.isEmpty {
          polygons[polygons.count - 1].append(ring)
        }
        ring = []
      default: throw FileError.unsupported
      }
    }
    return polygons
  }

  /// Protocol Buffers, as far as tiles use them.
  private struct Reader {
    enum Value {
      case integer(UInt64), bytes(Data), four(UInt32), eight(UInt64)
    }

    private let data: Data
    private var index: Data.Index

    init(_ data: Data) {
      self.data = data
      index = data.startIndex
    }

    var isAtEnd: Bool { index >= data.endIndex }

    mutating func varint() throws -> UInt64 {
      var value: UInt64 = 0
      for shift in stride(from: UInt64.zero, to: 64, by: 7) {
        guard index < data.endIndex else { throw FileError.cutShort }
        let byte = data[index]
        index += 1
        value |= UInt64(byte & 127) << shift
        if byte < 128 { return value }
      }
      throw FileError.cutShort
    }

    mutating func integer() throws -> Int {
      guard let integer = Int(exactly: try varint()) else { throw FileError.cutShort }
      return integer
    }

    mutating func next() throws -> (number: Int, value: Value)? {
      guard !isAtEnd else { return nil }
      let key = try integer()
      let value: Value = switch key & 7 {
      case 0: .integer(try varint())
      case 1: .eight(try fixed(8))
      case 2: .bytes(try take(try integer()))
      case 5: .four(UInt32(try fixed(4)))
      default: throw FileError.unsupported
      }
      return (key >> 3, value)
    }

    private mutating func take(_ count: Int) throws -> Data {
      guard count <= data.endIndex - index else { throw FileError.cutShort }
      defer { index += count }
      return data[index..<(index + count)]
    }

    private mutating func fixed(_ count: Int) throws -> UInt64 {
      try take(count).reversed().reduce(0) { $0 << 8 | UInt64($1) }
    }
  }
}
