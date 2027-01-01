//
//  CampusPlainBuildings.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Metal
import simd
import BuddyDomain
@preconcurrency import MapLibre

/// The style's own 3D buildings as triangles, for the landmarks to hide behind.
///
/// MapLibre draws them into an image of their own and lays it flat on the map, so their depth never
/// reaches another layer. These are read from the same tiles and only ever drawn into depth.
@MainActor
final class CampusPlainBuildings {
  struct Mesh: @unchecked Sendable {
    let vertices: any MTLBuffer
    let count: Int
  }

  /// One polygon of a building, in metres east, south and up from `origin`.
  private struct Block {
    let centre: SIMD2<Double>
    let triangles: [SIMD3<Float>]
  }

  /// In Web Mercator, 0 to 1. Close to what it is for, as its vertices are in single precision.
  nonisolated static let origin = mercator(CLLocationCoordinate2D(latitude: 36.37, longitude: 127.3625))
  nonisolated static let metresPerWorld = 40_075_016.686 * cos(36.37 * .pi / 180)

  /// By building, as the tiles are asked again and again while the map moves.
  private var blocks: [String: [Block]] = [:]
  private var shown: Set<String> = []

  /// The mesh of the buildings in `features`, or nil if it is the same as the last one.
  func mesh(of features: [any MLNFeature], around models: [CampusLandmarkLayer.Model], device: any MTLDevice) -> Mesh?? {
    var found: [String: [Block]] = [:]
    for feature in features {
      // Drawn as its parts instead.
      guard feature.attribute(forKey: "hide_3d") == nil,
            let top = (feature.attribute(forKey: "render_height") as? NSNumber)?.floatValue else { continue }
      let base = (feature.attribute(forKey: "render_min_height") as? NSNumber)?.floatValue ?? 0
      let polygons = (feature as? MLNMultiPolygonFeature)?.polygons ?? (feature as? MLNPolygonFeature).map { [$0] } ?? []
      guard top > base, let first = polygons.first, first.pointCount > 0 else { continue }
      // A building on the edge of a tile comes in pieces, with the same identifier.
      let corner = first.coordinates[0]
      let key = "\(feature.identifier ?? "")|\(corner.latitude),\(corner.longitude)|\(first.pointCount)|\(polygons.count)|\(base)|\(top)"
      guard found[key] == nil else { continue }
      found[key] = blocks[key] ?? polygons.compactMap { Self.block($0, from: base, to: top) }
    }
    blocks = found

    let names = Set(found.keys).union(models.map { "landmark|\($0.landmark.id)" })
    guard names != shown else { return nil }
    shown = names

    // The building a landmark stands for never hides it.
    let triangles = found.values.joined().filter { block in !models.contains { Self.covers($0, block.centre) } }.flatMap(\.triangles)
    guard !triangles.isEmpty, let buffer = device.makeBuffer(
      bytes: triangles, length: triangles.count * MemoryLayout<SIMD3<Float>>.stride, options: .storageModeShared
    ) else { return .some(nil) }
    return Mesh(vertices: buffer, count: triangles.count)
  }

  nonisolated static func mercator(_ coordinate: CLLocationCoordinate2D) -> SIMD2<Double> {
    let sine = sin(coordinate.latitude * .pi / 180)
    return SIMD2((coordinate.longitude + 180) / 360, 0.5 - log((1 + sine) / (1 - sine)) / (4 * .pi))
  }

  private static func metres(_ coordinate: CLLocationCoordinate2D) -> SIMD2<Double> {
    (mercator(coordinate) - origin) * metresPerWorld
  }

  private static func covers(_ item: CampusLandmarkLayer.Model, _ point: SIMD2<Double>) -> Bool {
    let (landmark, model) = (item.landmark, item.model)
    let offset = (point - metres(CLLocationCoordinate2D(latitude: landmark.latitude, longitude: landmark.longitude))) / landmark.scale
    let angle = landmark.bearing * .pi / 180
    let x = offset.x * cos(angle) + offset.y * sin(angle), z = offset.y * cos(angle) - offset.x * sin(angle)
    return x > Double(model.lower.x) && x < Double(model.upper.x) && z > Double(model.lower.z) && z < Double(model.upper.z)
  }

  private static func block(_ polygon: MLNPolygon, from base: Float, to top: Float) -> Block? {
    func ring(_ shape: MLNMultiPoint) -> [SIMD2<Float>] {
      var points = UnsafeBufferPointer(start: shape.coordinates, count: Int(shape.pointCount)).map { SIMD2<Float>(metres($0)) }
      if points.count > 1, points.first == points.last { points.removeLast() }
      return points
    }

    let outline = ring(polygon)
    guard outline.count >= 3 else { return nil }
    var triangles: [SIMD3<Float>] = []
    for wall in [outline] + (polygon.interiorPolygons ?? []).map(ring) {
      for (a, b) in zip(wall, wall.dropFirst() + wall.prefix(1)) {
        triangles += [
          SIMD3(a, base), SIMD3(b, base), SIMD3(b, top),
          SIMD3(a, base), SIMD3(b, top), SIMD3(a, top)
        ]
      }
    }
    // Over the courtyards too: who looks down into one sees its walls or floor, never a landmark beyond.
    triangles += roof(outline).map { SIMD3($0, top) }
    return Block(centre: SIMD2<Double>(outline.reduce(.zero, +) / Float(outline.count)), triangles: triangles)
  }

  /// Cuts corners off a simple outline until nothing is left of it.
  private static func roof(_ outline: [SIMD2<Float>]) -> [SIMD2<Float>] {
    func cross(_ o: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
      (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
    }

    var left = outline
    let area = zip(left, left.dropFirst() + left.prefix(1)).reduce(Float.zero) { $0 + cross(outline[0], $1.0, $1.1) }
    if area < 0 { left.reverse() }
    var triangles: [SIMD2<Float>] = []
    while left.count > 3 {
      let ear = left.indices.first { index in
        let a = left[(index + left.count - 1) % left.count], b = left[index], c = left[(index + 1) % left.count]
        guard cross(a, b, c) > 0 else { return false }
        return !left.contains { point in
          point != a && point != b && point != c
            && cross(a, b, point) >= 0 && cross(b, c, point) >= 0 && cross(c, a, point) >= 0
        }
      }
      // An outline that crosses itself keeps what was cut.
      guard let ear else { return triangles }
      triangles += [left[(ear + left.count - 1) % left.count], left[ear], left[(ear + 1) % left.count]]
      left.remove(at: ear)
    }
    return triangles + left
  }
}
