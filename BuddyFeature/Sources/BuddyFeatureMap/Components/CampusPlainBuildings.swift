//
//  CampusPlainBuildings.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import CoreLocation
import Metal
import simd
import BuddyDomain

/// The style's own 3D buildings as triangles, for the landmarks to hide behind.
///
/// MapLibre draws them into an image of their own and lays it flat on the map, so their depth never
/// reaches another layer. These are read from the same tiles and only ever drawn into depth.
enum CampusPlainBuildings {
  struct Mesh: @unchecked Sendable {
    let vertices: any MTLBuffer
    let count: Int
  }

  /// Where a landmark stands and how much room it takes, in the model's own units.
  struct Footprint: Hashable {
    let landmark: CampusLandmark
    let lower: SIMD3<Float>
    let upper: SIMD3<Float>
  }

  /// One building, in metres east, south and up from `origin`.
  struct Block {
    let centre: SIMD2<Double>
    let radius: Double
    let top: Double
    let triangles: [SIMD3<Float>]
  }

  /// In Web Mercator, 0 to 1. Close to what it is for, as its vertices are in single precision.
  static let origin = mercator(CLLocationCoordinate2D(latitude: 36.37, longitude: 127.3625))
  static let metresPerWorld = 40_075_016.686 * cos(36.37 * .pi / 180)

  /// How far from a building, in its heights, it can hide something: the lowest the camera looks at
  /// the ground is some 10 degrees, at the top of a tilted map.
  private static let reach = 6.0

  static func blocks(in tiles: URL) throws -> [Block] {
    try CampusBuildingTiles.buildings(in: tiles).compactMap(block)
  }

  /// The buildings that can stand in front of a landmark, or nil if there are none.
  static func mesh(of blocks: [Block], around footprints: [Footprint], device: any MTLDevice) -> Mesh? {
    let places = footprints.map { footprint in
      let landmark = footprint.landmark
      let corner = simd_max(simd_abs(footprint.lower), simd_abs(footprint.upper))
      return (
        footprint: footprint,
        centre: metres(CLLocationCoordinate2D(latitude: landmark.latitude, longitude: landmark.longitude)),
        radius: Double(simd_length(SIMD2(corner.x, corner.z))) * landmark.scale
      )
    }
    let triangles = blocks.filter { block in
      places.contains { simd_distance($0.centre, block.centre) < $0.radius + block.radius + block.top * reach }
        // The building a landmark stands for never hides it.
        && !places.contains { covers($0.footprint, block.centre) }
    }.flatMap(\.triangles)
    guard !triangles.isEmpty, let buffer = device.makeBuffer(
      bytes: triangles, length: triangles.count * MemoryLayout<SIMD3<Float>>.stride, options: .storageModeShared
    ) else { return nil }
    return Mesh(vertices: buffer, count: triangles.count)
  }

  static func mercator(_ coordinate: CLLocationCoordinate2D) -> SIMD2<Double> {
    let sine = sin(coordinate.latitude * .pi / 180)
    return SIMD2((coordinate.longitude + 180) / 360, 0.5 - log((1 + sine) / (1 - sine)) / (4 * .pi))
  }

  private static func metres(_ coordinate: CLLocationCoordinate2D) -> SIMD2<Double> {
    (mercator(coordinate) - origin) * metresPerWorld
  }

  private static func covers(_ footprint: Footprint, _ point: SIMD2<Double>) -> Bool {
    let landmark = footprint.landmark
    let offset = (point - metres(CLLocationCoordinate2D(latitude: landmark.latitude, longitude: landmark.longitude))) / landmark.scale
    let angle = landmark.bearing * .pi / 180
    let x = offset.x * cos(angle) + offset.y * sin(angle), z = offset.y * cos(angle) - offset.x * sin(angle)
    return x > Double(footprint.lower.x) && x < Double(footprint.upper.x) && z > Double(footprint.lower.z) && z < Double(footprint.upper.z)
  }

  private static func block(_ building: CampusBuildingTiles.Building) -> Block? {
    let rings = building.rings.map { $0.map { SIMD2<Float>(metres($0)) } }
    guard let outline = rings.first, outline.count >= 3 else { return nil }
    let (base, top) = (Float(building.base), Float(building.top))
    var triangles: [SIMD3<Float>] = []
    for wall in rings {
      for (a, b) in zip(wall, wall.dropFirst() + wall.prefix(1)) {
        triangles += [
          SIMD3(a, base), SIMD3(b, base), SIMD3(b, top),
          SIMD3(a, base), SIMD3(b, top), SIMD3(a, top)
        ]
      }
    }
    // Over the courtyards too: who looks down into one sees its walls or floor, never a landmark beyond.
    triangles += roof(outline).map { SIMD3($0, top) }
    let centre = outline.reduce(.zero, +) / Float(outline.count)
    let radius = outline.reduce(Float.zero) { max($0, simd_distance($1, centre)) }
    return Block(centre: SIMD2<Double>(centre), radius: Double(radius), top: building.top, triangles: triangles)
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
