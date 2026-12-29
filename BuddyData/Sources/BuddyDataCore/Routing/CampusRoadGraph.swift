//
//  CampusRoadGraph.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation
import BuddyDomain

/// The roads and paths around campus, from the map release's routing file, and the search for the
/// quickest walk along them. The file covers driving too, which nothing here uses.
struct CampusRoadGraph: Sendable {
  /// As the file has it: flat lists of numbers.
  private struct File: Decodable {
    /// Longitude and latitude of each node in turn.
    let nodes: [Double]
    /// For each node, the modes whose main network it is on: 1 for walking, 2 for driving.
    let snap: [UInt8]
    /// Five numbers an edge: its two nodes, decimetres, flags and km/h.
    let edges: [Int]
  }

  private struct Edge {
    let target: Int32
    let length: Float
    let flags: UInt8
  }

  private enum Flag {
    static let walk: UInt8 = 1
    /// Drivable one way or the other.
    static let road: UInt8 = 2 | 4
    static let steps: UInt8 = 8
  }

  /// Metres a second, about 4.7 km/h.
  static let walkingSpeed = 1.3
  private static let stepsFactor = 1.6
  /// Walking along a road costs this much more than along a path. It steers the choice of path
  /// and isn't part of the time shown.
  private static let roadFactor = 1.22

  private let points: [CampusRoute.Point]
  private let snap: [UInt8]
  /// Every node's edges back to back; node `n` has those from `firstEdge[n]` up to `firstEdge[n + 1]`.
  private let edges: [Edge]
  private let firstEdge: [Int32]

  init(data: Data) throws {
    let file = try JSONDecoder().decode(File.self, from: data)
    let count = file.nodes.count / 2
    let isSound = file.nodes.count == count * 2 && file.snap.count == count && file.edges.count.isMultiple(of: 5)
      && stride(from: 0, to: file.edges.count, by: 5).allSatisfy { index in
        (0..<count).contains(file.edges[index]) && (0..<count).contains(file.edges[index + 1])
          && file.edges[index + 2] >= 0 && (0...255).contains(file.edges[index + 3])
      }
    guard isSound else { throw CampusMapRepositoryError.corruptedFile }

    points = (0..<count).map { CampusRoute.Point(latitude: file.nodes[$0 * 2 + 1], longitude: file.nodes[$0 * 2]) }
    snap = file.snap

    let walkable = stride(from: 0, to: file.edges.count, by: 5).filter { UInt8(file.edges[$0 + 3]) & Flag.walk != 0 }
    var firstEdge = [Int32](repeating: 0, count: count + 1)
    for index in walkable {
      firstEdge[file.edges[index] + 1] += 1
      firstEdge[file.edges[index + 1] + 1] += 1
    }
    for node in 0..<count { firstEdge[node + 1] += firstEdge[node] }

    var next = firstEdge
    var edges = [Edge](repeating: Edge(target: 0, length: 0, flags: 0), count: walkable.count * 2)
    for index in walkable {
      let ends = (file.edges[index], file.edges[index + 1])
      for (source, target) in [ends, (ends.1, ends.0)] {
        edges[Int(next[source])] = Edge(
          target: Int32(target),
          length: Float(file.edges[index + 2]) / 10,
          flags: UInt8(file.edges[index + 3])
        )
        next[source] += 1
      }
    }
    self.edges = edges
    self.firstEdge = firstEdge
  }

  // MARK: - Search

  /// The quickest walk to each of `ends`, or nil where nothing leads there. One search for all of
  /// them (Dijkstra's), as they are mostly close together.
  func walks(from start: CampusRoute.Point, to ends: [CampusRoute.Point]) -> [CampusRoute?] {
    guard let source = nearestNode(to: start) else { return ends.map { _ in nil } }
    let goals = ends.map(nearestNode)

    var cost = [Double](repeating: .infinity, count: points.count)
    var incoming = [(node: Int32, edge: Int32)](repeating: (-1, -1), count: points.count)
    var isSettled = [Bool](repeating: false, count: points.count)
    var remaining = Set(goals.compactMap { $0 })
    var queue = MinHeap()
    cost[source] = 0
    queue.push(source, priority: 0)

    while !remaining.isEmpty, let node = queue.pop() {
      guard !isSettled[node] else { continue }
      isSettled[node] = true
      remaining.remove(node)
      for index in Int(firstEdge[node])..<Int(firstEdge[node + 1]) {
        let edge = edges[index]
        let target = Int(edge.target)
        let total = cost[node] + seconds(along: edge) * (edge.flags & Flag.road != 0 ? Self.roadFactor : 1)
        guard total < cost[target] else { continue }
        cost[target] = total
        incoming[target] = (Int32(node), Int32(index))
        queue.push(target, priority: total)
      }
    }

    return zip(ends, goals).map { end, goal in
      guard let goal, isSettled[goal] else { return nil }
      // The ends are off the network, such as in a building.
      let approach = start.distance(to: points[source]) + points[goal].distance(to: end)
      var distance = approach, duration = approach / Self.walkingSpeed
      var path = [points[goal]]
      var node = goal
      while node != source {
        let (previous, index) = incoming[node]
        distance += Double(edges[Int(index)].length)
        duration += seconds(along: edges[Int(index)])
        node = Int(previous)
        path.append(points[node])
      }
      return CampusRoute(start: start, end: end, path: path.reversed(), distance: distance, duration: duration)
    }
  }

  private func seconds(along edge: Edge) -> Double {
    Double(edge.length) / Self.walkingSpeed * (edge.flags & Flag.steps != 0 ? Self.stepsFactor : 1)
  }

  private func nearestNode(to point: CampusRoute.Point) -> Int? {
    var nearest: (node: Int, distance: Double)?
    var nearestPath: (node: Int, distance: Double)?
    for node in points.indices where snap[node] & 1 != 0 {
      let distance = point.distance(to: points[node])
      if distance < nearest?.distance ?? .infinity { nearest = (node, distance) }
      if snap[node] == 1, distance < nearestPath?.distance ?? .infinity { nearestPath = (node, distance) }
    }
    // By a kerb the nearest node can be the middle of the road; start from the path beside it.
    if let nearest, let nearestPath, nearestPath.distance <= min(9, nearest.distance + 3) {
      return nearestPath.node
    }
    return nearest?.node
  }
}

private extension CampusRoute.Point {
  /// Metres, near enough over a few kilometres.
  func distance(to other: Self) -> Double {
    let x = (other.longitude - longitude) * .pi / 180 * cos((latitude + other.latitude) / 2 * .pi / 180)
    let y = (other.latitude - latitude) * .pi / 180
    return 6_371_008.8 * (x * x + y * y).squareRoot()
  }
}

/// A binary heap of nodes, the lowest priority first.
private struct MinHeap {
  private var items: [(priority: Double, node: Int)] = []

  mutating func push(_ node: Int, priority: Double) {
    items.append((priority, node))
    var index = items.count - 1
    while index > 0 {
      let parent = (index - 1) / 2
      guard items[index].priority < items[parent].priority else { break }
      items.swapAt(index, parent)
      index = parent
    }
  }

  mutating func pop() -> Int? {
    guard !items.isEmpty else { return nil }
    items.swapAt(0, items.count - 1)
    let first = items.removeLast()
    var index = 0
    while true {
      var lowest = index
      for child in [index * 2 + 1, index * 2 + 2] where child < items.count && items[child].priority < items[lowest].priority {
        lowest = child
      }
      guard lowest != index else { return first.node }
      items.swapAt(index, lowest)
      index = lowest
    }
  }
}
