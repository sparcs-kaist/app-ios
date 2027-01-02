//
//  SearchViewModelTests.swift
//  BuddyFeature
//

import Testing
import Factory
import BuddyTestSupport
@testable import BuddyFeatureSearch
@testable import BuddyDomain

/// Serialized, as the tests register mocks on the shared container.
@Suite("SearchViewModel Tests", .serialized)
@MainActor
struct SearchViewModelTests {
  private static let post = AraPost.mockList[0]
  private static let course = CourseSummary.mockList[0]
  private static let room = TaxiRoom.mockList[0]

  @Test("Everything arrives")
  func allSections() async {
    let viewModel = await search()

    #expect(viewModel.state == .loaded)
    #expect(viewModel.sectionErrors.isEmpty)
    #expect(viewModel.posts.map(\.id) == [Self.post.id])
    #expect(viewModel.courses.map(\.id) == [Self.course.id])
    #expect(viewModel.taxiRooms.map(\.title) == [Self.room.title])
  }

  @Test("Taxi being down leaves posts and courses")
  func taxiDown() async {
    let viewModel = await search(taxiFails: true)

    #expect(viewModel.state == .loaded)
    #expect(viewModel.sectionErrors.keys.sorted { $0.rawValue < $1.rawValue } == [.taxi])
    #expect(viewModel.posts.map(\.id) == [Self.post.id])
    #expect(viewModel.courses.map(\.id) == [Self.course.id])
  }

  @Test("Ara being down leaves rides and courses")
  func araDown() async {
    let viewModel = await search(araFails: true)

    #expect(viewModel.state == .loaded)
    #expect(Array(viewModel.sectionErrors.keys) == [.posts])
    #expect(viewModel.taxiRooms.map(\.title) == [Self.room.title])
    #expect(viewModel.courses.map(\.id) == [Self.course.id])
  }

  @Test("OTL being down leaves posts and rides")
  func otlDown() async {
    let viewModel = await search(otlFails: true)

    #expect(viewModel.state == .loaded)
    #expect(Array(viewModel.sectionErrors.keys) == [.courses])
    #expect(viewModel.posts.map(\.id) == [Self.post.id])
    #expect(viewModel.taxiRooms.map(\.title) == [Self.room.title])
  }

  @Test("Everything being down is an error")
  func everythingDown() async {
    let viewModel = await search(araFails: true, taxiFails: true, otlFails: true)

    guard case .error = viewModel.state else {
      Issue.record("Expected an error, got \(viewModel.state)")
      return
    }
  }

  @Test("Taxi being down is an error when only rides are shown")
  func taxiDownInRides() async {
    let viewModel = await search(scope: .taxi, taxiFails: true)

    guard case .error = viewModel.state else {
      Issue.record("Expected an error, got \(viewModel.state)")
      return
    }
  }

  // MARK: - Helpers
  private func search(
    scope: SearchScope = .all,
    araFails: Bool = false,
    taxiFails: Bool = false,
    otlFails: Bool = false
  ) async -> SearchViewModel {
    let board = MockAraBoardUseCase()
    board.fetchPostsHandler = { _ in
      if araFails { throw TestError.testFailure }
      return AraPostPage(pages: 1, items: 1, currentPage: 1, results: [AraPost.mockList[0]])
    }
    Container.shared.araBoardUseCase.register { board }
    Container.shared.taxiRoomRepository.register { StubTaxiRoomRepository(fails: taxiFails) }
    Container.shared.taxiLocationUseCase.register { StubTaxiLocationUseCase() }
    Container.shared.v2CourseUseCase.register { StubCourseUseCase(fails: otlFails) }
    Container.shared.v2LectureUseCase.register { nil }
    Container.shared.userUseCase.register { nil }
    defer {
      Container.shared.v2LectureUseCase.reset()
      Container.shared.userUseCase.reset()
      Container.shared.araBoardUseCase.reset()
      Container.shared.taxiRoomRepository.reset()
      Container.shared.taxiLocationUseCase.reset()
      Container.shared.v2CourseUseCase.reset()
    }

    let viewModel = SearchViewModel()
    viewModel.searchScope = scope
    // Its own search waits for typing to pause; this one replaces it.
    viewModel.searchText = Self.room.title
    await viewModel.scopedFetch()
    return viewModel
  }
}

private struct StubCourseUseCase: CourseUseCaseProtocol {
  let fails: Bool

  func searchCourse(request: CourseSearchRequest) async throws -> [CourseSummary] {
    if fails { throw TestError.testFailure }
    return [CourseSummary.mockList[0]]
  }
  func getCourse(courseID: Int) async throws -> Course { throw TestError.notConfigured }
}

private actor StubTaxiLocationUseCase: TaxiLocationUseCaseProtocol {
  let locations: [TaxiLocation] = []
  func fetchLocations() async throws { }
  func queryLocation(_ query: String) -> [TaxiLocation] { [] }
}

private struct StubTaxiRoomRepository: TaxiRoomRepositoryProtocol {
  let fails: Bool

  func fetchRooms() async throws -> [TaxiRoom] {
    if fails { throw TestError.testFailure }
    return [TaxiRoom.mockList[0]]
  }
  func fetchMyRooms() async throws -> (onGoing: [TaxiRoom], done: [TaxiRoom]) { throw TestError.notConfigured }
  func fetchLocations() async throws -> [TaxiLocation] { throw TestError.notConfigured }
  func createRoom(with: TaxiCreateRoom) async throws -> TaxiRoom { throw TestError.notConfigured }
  func joinRoom(id: String) async throws -> TaxiRoom { throw TestError.notConfigured }
  func leaveRoom(id: String) async throws -> TaxiRoom { throw TestError.notConfigured }
  func getRoom(id: String) async throws -> TaxiRoom { throw TestError.notConfigured }
  func getPublicRoom(id: String) async throws -> TaxiRoom { throw TestError.notConfigured }
  func commitSettlement(id: String, settlementAmount: Int) async throws -> TaxiRoom { throw TestError.notConfigured }
  func commitPayment(id: String) async throws -> TaxiRoom { throw TestError.notConfigured }
  func updateArrival(id: String, isArrived: Bool) async throws -> TaxiRoom { throw TestError.notConfigured }
  func updateCarrier(id: String, hasCarrier: Bool) async throws -> TaxiRoom { throw TestError.notConfigured }
}
