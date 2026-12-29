import Foundation
import Testing
import BuddyDomain
@testable import BuddyDataCore

@Suite("Campus directions")
struct CampusRoadGraphTests {
  /// Four corners about 100 m apart, and a fifth off on its own:
  ///
  ///     3 ─ stairs ─ 2     4
  ///     │            │
  ///     0 ── road ── 1
  private static let square = """
    {"version":1,
     "nodes":[127.3600,36.3700, 127.3611,36.3700, 127.3611,36.3709, 127.3600,36.3709, 127.3700,36.3700],
     "snap":[3,3,3,3,3],
     "edges":[0,1,1000,3,36, 1,2,1000,1,0, 3,2,1000,9,0, 0,3,1000,1,0]}
    """
  private static let corners = [(36.3700, 127.3600), (36.3700, 127.3611), (36.3709, 127.3611), (36.3709, 127.3600), (36.3700, 127.3700)]
    .map { CampusRoute.Point(latitude: $0.0, longitude: $0.1) }

  private func walks(_ start: Int, _ ends: [Int]) throws -> [CampusRoute?] {
    try CampusRoadGraph(data: Data(Self.square.utf8)).walks(from: Self.corners[start], to: ends.map { Self.corners[$0] })
  }

  @Test func findsTheWalkToEachEnd() throws {
    let walks = try walks(0, [1, 3, 0])

    #expect(walks.map { $0?.path } == [[0, 1], [0, 3], [0]].map { $0.map { Self.corners[$0] } })
    #expect(try abs(#require(walks[0]).distance - 100) < 0.1)
    #expect(try abs(#require(walks[0]).duration - 100 / 1.3) < 0.1)
    #expect(walks[2]?.distance == 0)
  }

  @Test func walksEitherWayAlongAOneWayRoad() throws {
    #expect(try walks(1, [0])[0]?.path == [Self.corners[1], Self.corners[0]])
  }

  @Test func takesLongerOnStairs() throws {
    let walk = try #require(try walks(3, [2])[0])

    // Still quicker than round the other three sides.
    #expect(walk.path == [Self.corners[3], Self.corners[2]])
    #expect(abs(walk.duration - 100 / 1.3 * 1.6) < 0.1)
  }

  @Test func findsNoWayToSomewhereUnconnected() throws {
    let walks = try walks(0, [4, 1])

    #expect(walks[0] == nil)
    #expect(walks[1] != nil)
  }

  @Test func countsTheWalkFromInsideABuilding() throws {
    let inside = CampusRoute.Point(latitude: 36.3698, longitude: 127.3600)
    let graph = try CampusRoadGraph(data: Data(Self.square.utf8))

    let walk = try #require(graph.walks(from: inside, to: [Self.corners[3]])[0])

    #expect(walk.start == inside)
    #expect(walk.path.first == Self.corners[0])
    // About 22 m to the road, then 100 m.
    #expect(abs(walk.distance - 122.2) < 0.5)
  }

  @Test func refusesAGraphThatPointsNowhere() {
    let broken = #"{"nodes":[127.36,36.37],"snap":[3],"edges":[0,7,1000,3,30]}"#

    #expect(throws: CampusMapRepositoryError.self) { try CampusRoadGraph(data: Data(broken.utf8)) }
  }
}
