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

  // MARK: - Driving

  /// The same corners, joined by roads: one way from 0 to 1, a slow way straight back, and a fast one
  /// round by 2 and 3.
  private static let streets = """
    {"version":1,
     "nodes":[127.3600,36.3700, 127.3611,36.3700, 127.3611,36.3709, 127.3600,36.3709, 127.3700,36.3700],
     "snap":[3,3,3,3,1],
     "edges":[0,1,1000,3,50, 1,0,1000,2,10, 1,2,1000,7,60, 3,2,1000,5,60, 3,0,1000,2,60, 0,2,1400,1,0]}
    """

  private func drive(_ start: Int, _ end: Int) throws -> CampusRoute? {
    try CampusRoadGraph(data: Data(Self.streets.utf8)).drive(from: Self.corners[start], to: Self.corners[end])
  }

  @Test func drivesAtTheRoadsSpeed() throws {
    let drive = try #require(try drive(0, 1))

    #expect(drive.path == [Self.corners[0], Self.corners[1]])
    #expect(abs(drive.distance - 100) < 0.1)
    #expect(abs(drive.duration - 100 / (50 / 3.6) * CampusRoadGraph.drivingFactor) < 0.1)
  }

  @Test func takesTheQuickestRoadsRatherThanTheShortest() throws {
    #expect(try drive(1, 0)?.path == [1, 2, 3, 0].map { Self.corners[$0] })
  }

  @Test func keepsToOneWayRoadsAndOffPaths() throws {
    // The footpath from 0 to 2 is shorter, and 3 to 0 can't be driven the other way.
    #expect(try drive(0, 3)?.path == [0, 1, 2, 3].map { Self.corners[$0] })
  }

  @Test func findsNoDriveOffTheMap() throws {
    let graph = try CampusRoadGraph(data: Data(Self.streets.utf8))

    #expect(graph.drive(from: Self.corners[0], to: .init(latitude: 36.45, longitude: 127.36)) == nil)
  }

  @Test func refusesAGraphThatPointsNowhere() {
    let broken = #"{"nodes":[127.36,36.37],"snap":[3],"edges":[0,7,1000,3,30]}"#

    #expect(throws: CampusMapRepositoryError.self) { try CampusRoadGraph(data: Data(broken.utf8)) }
  }
}

@Suite("OLEV directions")
struct OLEVRideTests {
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar
  }()

  /// Three stops ten minutes apart, on weekdays at 9:00 and 10:00.
  private func timetable(loop: Int? = 30) -> OLEVTimetable {
    OLEVTimetable(
      services: [.init(days: [2, 3, 4, 5, 6], departures: [540, 600])],
      stops: [.init(placeID: "a", offset: 0), .init(placeID: "b", offset: 10), .init(placeID: "c", offset: 20)],
      loopDuration: loop
    )
  }

  /// Wednesday 30 December 2026, unless another day is given.
  private func time(_ hour: Int, _ minute: Int, day: Int = 30) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
  }

  private func ride(
    at date: Date, to: [TimeInterval?], from: [TimeInterval?], direct: TimeInterval? = nil, loop: Int? = 30
  ) -> OLEVRide? {
    timetable(loop: loop).quickestRide(from: date, walksToStops: to, walksFromStops: from, directWalk: direct, calendar: calendar)
  }

  @Test func ridesBetweenTheNearestStops() {
    let ride = ride(at: time(8, 50), to: [120, 900, 1800], from: [1800, 900, 120])

    #expect(ride == OLEVRide(boardingStop: 0, alightingStop: 2, departs: time(9, 0), arrives: time(9, 20)))
  }

  @Test func takesTheNextBusWhenThisOneCantBeCaught() {
    // Five minutes' walk, four before the bus.
    let ride = ride(at: time(8, 56), to: [300, nil, nil], from: [nil, 60, nil])

    #expect(ride?.departs == time(10, 0))
  }

  @Test func staysOnRoundTheLoop() {
    #expect(ride(at: time(9, 0), to: [nil, nil, 60], from: [60, nil, nil])
      == OLEVRide(boardingStop: 2, alightingStop: 0, departs: time(9, 20), arrives: time(9, 30)))
    // Past the first stop, with the ten o'clock bus.
    #expect(ride(at: time(9, 0), to: [nil, nil, 60], from: [nil, 60, nil])
      == OLEVRide(boardingStop: 2, alightingStop: 1, departs: time(9, 20), arrives: time(10, 10)))
    #expect(ride(at: time(9, 0), to: [nil, nil, 60], from: [60, 60, nil], loop: nil) == nil)
  }

  @Test func leavesOutRidesThatDontSaveWalking() {
    // Past stop b to a, only to ride back to b.
    #expect(ride(at: time(8, 0), to: [480, 240, nil], from: [540, 300, nil], direct: 480) == nil)
    #expect(ride(at: time(8, 0), to: [100, 240, nil], from: [540, 300, nil], direct: 480) != nil)
  }

  @Test func findsNothingAfterTheLastBusOrAtTheWeekend() {
    #expect(ride(at: time(10, 1), to: [60, nil, nil], from: [nil, 60, 60]) == nil)
    #expect(ride(at: time(8, 0, day: 27), to: [60, 60, 60], from: [60, 60, 60]) == nil)
  }
}
