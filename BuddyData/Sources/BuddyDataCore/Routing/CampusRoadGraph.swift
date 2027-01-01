//
//  CampusRoadGraph.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation
import BuddyDomain

/// The roads and paths around campus, from the map release's routing file, and the search for the
/// quickest walk or drive along them.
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
    /// Kilometres an hour.
    let speed: UInt8
  }

  private enum Flag {
    static let walk: UInt8 = 1
    /// Drivable along the edge, and against it.
    static let drive: UInt8 = 2
    static let driveBack: UInt8 = 4
    /// Drivable one way or the other.
    static let road = drive | driveBack
    static let steps: UInt8 = 8
  }

  /// Metres a second, about 4.7 km/h.
  static let walkingSpeed = 1.3
  private static let stepsFactor = 1.6
  /// Walking along a road costs this much more than along a path. It steers the choice of path
  /// and isn't part of the time shown.
  private static let roadFactor = 1.22
  /// A drive takes this much longer than at the speed limit all the way, for lights, turns and other
  /// cars. It puts rides across the city where Apple Maps has them, at about 25 km/h.
  static let drivingFactor = 2.0
  /// Metres beyond the nearest road to look for others to start or end on. The nearest can be the
  /// wrong side of a divided road, which would begin with a long way round.
  private static let kerbReach = 30.0
  /// Metres to the nearest road past which a point isn't on this map.
  private static let drivingReach = 500.0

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
          && (0...255).contains(file.edges[index + 4])
      }
    guard isSound else { throw CampusMapRepositoryError.corruptedFile }

    points = (0..<count).map { CampusRoute.Point(latitude: file.nodes[$0 * 2 + 1], longitude: file.nodes[$0 * 2]) }
    snap = file.snap

    let indices = stride(from: 0, to: file.edges.count, by: 5)
    var firstEdge = [Int32](repeating: 0, count: count + 1)
    for index in indices {
      firstEdge[file.edges[index] + 1] += 1
      firstEdge[file.edges[index + 1] + 1] += 1
    }
    for node in 0..<count { firstEdge[node + 1] += firstEdge[node] }

    var next = firstEdge
    var edges = [Edge](repeating: Edge(target: 0, length: 0, flags: 0, speed: 0), count: indices.underestimatedCount * 2)
    for index in indices {
      let ends = (file.edges[index], file.edges[index + 1])
      let flags = UInt8(file.edges[index + 3])
      // From its other end, an edge is drivable the other way round.
      let flagsBack = flags & ~Flag.road
        | (flags & Flag.drive != 0 ? Flag.driveBack : 0) | (flags & Flag.driveBack != 0 ? Flag.drive : 0)
      for (source, target, flags) in [(ends.0, ends.1, flags), (ends.1, ends.0, flagsBack)] {
        edges[Int(next[source])] = Edge(
          target: Int32(target),
          length: Float(file.edges[index + 2]) / 10,
          flags: flags,
          speed: UInt8(file.edges[index + 4])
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

    let search = search(from: [(source, 0)], to: Set(goals.compactMap { $0 })) { edge in
      guard edge.flags & Flag.walk != 0 else { return nil }
      return seconds(along: edge) * (edge.flags & Flag.road != 0 ? Self.roadFactor : 1)
    }

    return zip(ends, goals).map { end, goal in
      guard let goal, let (path, edges) = search.way(to: goal) else { return nil }
      // The ends are off the network, such as in a building.
      let approach = start.distance(to: points[source]) + points[goal].distance(to: end)
      return CampusRoute(
        start: start,
        end: end,
        path: path.map { points[$0] },
        distance: edges.reduce(approach) { $0 + Double($1.length) },
        duration: edges.reduce(approach / Self.walkingSpeed) { $0 + seconds(along: $1) }
      )
    }
  }

  /// The quickest drive, or nil where no road leads there or either end is off the map.
  func drive(from start: CampusRoute.Point, to end: CampusRoute.Point) -> CampusRoute? {
    let sources = roadNodes(near: start)
    let goals = roadNodes(near: end)
    let search = search(from: sources.map { ($0.node, $0.distance / Self.walkingSpeed) }, to: Set(goals.map(\.node))) { edge in
      edge.flags & Flag.drive != 0 ? drivingSeconds(along: edge) : nil
    }
    let best = goals
      .filter { search.isSettled[$0.node] }
      .min { search.cost[$0.node] + $0.distance / Self.walkingSpeed < search.cost[$1.node] + $1.distance / Self.walkingSpeed }
    guard let best, let (path, edges) = search.way(to: best.node) else { return nil }
    return CampusRoute(
      start: start,
      end: end,
      path: path.map { points[$0] },
      // The car's part alone: the few steps to it aren't the ride.
      distance: edges.reduce(0) { $0 + Double($1.length) },
      duration: edges.reduce(0) { $0 + drivingSeconds(along: $1) }
    )
  }

  private struct Search {
    var cost: [Double]
    var isSettled: [Bool]
    /// How each node is reached: from which other, along which edge.
    var incoming: [(node: Int32, edge: Int32)]
    let edges: [Edge]

    /// The nodes from where the search began to `goal`, and the edges between them.
    func way(to goal: Int) -> (nodes: [Int], edges: [Edge])? {
      guard isSettled[goal] else { return nil }
      var nodes = [goal], way: [Edge] = []
      while let node = nodes.last, incoming[node].node >= 0 {
        way.append(edges[Int(incoming[node].edge)])
        nodes.append(Int(incoming[node].node))
      }
      return (nodes.reversed(), way.reversed())
    }
  }

  /// Dijkstra's, until every goal is reached. `cost` is nil for an edge that can't be taken.
  private func search(from sources: [(node: Int, cost: Double)], to goals: Set<Int>, cost edgeCost: (Edge) -> Double?) -> Search {
    var search = Search(
      cost: [Double](repeating: .infinity, count: points.count),
      isSettled: [Bool](repeating: false, count: points.count),
      incoming: [(node: Int32, edge: Int32)](repeating: (-1, -1), count: points.count),
      edges: edges
    )
    var remaining = goals
    var queue = MinHeap()
    for source in sources {
      search.cost[source.node] = source.cost
      queue.push(source.node, priority: source.cost)
    }

    while !remaining.isEmpty, let node = queue.pop() {
      guard !search.isSettled[node] else { continue }
      search.isSettled[node] = true
      remaining.remove(node)
      for index in Int(firstEdge[node])..<Int(firstEdge[node + 1]) {
        let edge = edges[index]
        let target = Int(edge.target)
        guard let seconds = edgeCost(edge), search.cost[node] + seconds < search.cost[target] else { continue }
        search.cost[target] = search.cost[node] + seconds
        search.incoming[target] = (Int32(node), Int32(index))
        queue.push(target, priority: search.cost[target])
      }
    }
    return search
  }

  private func drivingSeconds(along edge: Edge) -> Double {
    Double(edge.length) / (Double(max(edge.speed, 5)) / 3.6) * Self.drivingFactor
  }

  private func roadNodes(near point: CampusRoute.Point) -> [(node: Int, distance: Double)] {
    let nodes = points.indices.lazy.filter { snap[$0] & 2 != 0 }.map { (node: $0, distance: point.distance(to: points[$0])) }
    guard let nearest = nodes.map(\.distance).min(), nearest <= Self.drivingReach else { return [] }
    return nodes.filter { $0.distance <= nearest + Self.kerbReach }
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
