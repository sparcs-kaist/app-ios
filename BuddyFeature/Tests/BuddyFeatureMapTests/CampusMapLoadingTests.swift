//
//  CampusMapLoadingTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import Testing
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureMap

extension MapTests {
  @MainActor
  @Suite("Loading the map")
  struct Loading {
    private static let library = CampusPlace(
      id: "lib", name: "Library", nameKo: "도서관", category: .library, latitude: 36.37, longitude: 127.36
    )

    private let map = MockCampusMapRepository()

    init() {
      map.placesResult = .success([Self.library])
      setupMapTestDependencies(map: map)
    }

    @Test("Leaving the tab while the map loads doesn't leave it loading for good")
    func loadsOnAfterTheViewLeft() async {
      defer { tearDownMapTestDependencies() }
      let gate = Gate()
      map.onFetchTiles = { await gate.pass() }
      let viewModel = CampusMapViewModel()

      let view = Task { await viewModel.fetchPlaces() }
      await gate.someoneWaits()
      view.cancel()
      // Back on the tab, before the first load is done.
      let viewAgain = Task { await viewModel.fetchPlaces() }
      gate.open()
      await viewAgain.value

      #expect(viewModel.state == .loaded)
      #expect(viewModel.places.map(\.id) == ["lib"])
      #expect(map.fetchTilesCallCount == 1)
    }

    @Test("A map that couldn't be loaded says so, and loads when asked again")
    func loadsAfterAFailure() async {
      defer { tearDownMapTestDependencies() }
      map.placesResult = .failure(TestError.testFailure)
      let viewModel = CampusMapViewModel()

      await viewModel.fetchPlaces()
      #expect(viewModel.state == .error(message: "Test failure"))

      map.placesResult = .success([Self.library])
      await viewModel.fetchPlaces()
      #expect(viewModel.state == .loaded)
    }

    @Test("The saved map stays on screen without a connection")
    func keepsTheSavedMap() async {
      defer { tearDownMapTestDependencies() }
      map.savedPlaces = [Self.library]
      map.placesResult = .failure(TestError.testFailure)
      let viewModel = CampusMapViewModel()

      await viewModel.fetchPlaces()

      #expect(viewModel.state == .loaded)
      #expect(viewModel.places.map(\.id) == ["lib"])
    }

    // MARK: - Shuttle

    @Test("A timetable that couldn't be loaded is told apart from there being no buses")
    func tellsOfAFailedTimetable() async {
      defer { tearDownMapTestDependencies() }
      map.timetableError = TestError.testFailure
      let viewModel = CampusMapViewModel()
      #expect(viewModel.olevTimetableState == .loading)
      await viewModel.fetchPlaces()
      #expect(viewModel.olevTimetableState == .failed)

      map.timetableError = nil
      map.timetable = OLEVTimetable(departures: [600], stops: [.init(placeID: "lib", offset: 0)])
      await viewModel.loadOLEVTimetable()
      #expect(viewModel.olevTimetableState == .loaded)
      #expect(viewModel.olevStops.map(\.id) == ["lib"])
    }

    @Test("A saved map without a connection says the timetable is missing")
    func tellsOfAMissingTimetableOffline() async {
      defer { tearDownMapTestDependencies() }
      map.savedPlaces = [Self.library]
      map.placesResult = .failure(TestError.testFailure)
      let viewModel = CampusMapViewModel()

      await viewModel.fetchPlaces()

      #expect(viewModel.state == .loaded)
      #expect(viewModel.olevTimetableState == .failed)
    }

    @Test("A timetable already here stays when loading it again fails")
    func keepsTheTimetable() async {
      defer { tearDownMapTestDependencies() }
      map.timetable = OLEVTimetable(departures: [600], stops: [.init(placeID: "lib", offset: 0)])
      let viewModel = CampusMapViewModel()
      await viewModel.fetchPlaces()

      map.timetableError = TestError.testFailure
      await viewModel.loadOLEVTimetable()

      #expect(viewModel.olevTimetableState == .loaded)
      #expect(viewModel.olevStops.map(\.id) == ["lib"])
    }

    // MARK: - Details

    @Test("Details that couldn't be loaded are told apart from there being none")
    func tellsOfFailedDetails() async {
      defer { tearDownMapTestDependencies() }
      let viewModel = CampusMapViewModel()
      await viewModel.fetchPlaces()
      map.detailsResult = .failure(TestError.testFailure)

      await viewModel.loadDetails(for: Self.library)
      #expect(viewModel.hasFailedDetails(of: Self.library))

      map.detailsResult = .success(CampusPlaceDetails(phoneNumber: "042-350-2221"))
      await viewModel.loadDetails(for: Self.library)
      #expect(!viewModel.hasFailedDetails(of: Self.library))
      #expect(viewModel.place(id: "lib")?.phoneNumber == "042-350-2221")
    }

    @Test("Details outlive the row that asked for them, and are asked for once")
    func loadsDetailsOnce() async {
      defer { tearDownMapTestDependencies() }
      let viewModel = CampusMapViewModel()
      await viewModel.fetchPlaces()
      let gate = Gate()
      map.onFetchDetails = { await gate.pass() }
      map.detailsResult = .success(CampusPlaceDetails(phoneNumber: "042-350-2221"))

      let row = Task { await viewModel.loadDetails(for: Self.library) }
      await gate.someoneWaits()
      row.cancel()
      let page = Task { await viewModel.loadDetails(for: Self.library) }
      gate.open()
      await page.value
      await viewModel.loadDetails(for: Self.library)

      #expect(!viewModel.hasFailedDetails(of: Self.library))
      #expect(viewModel.place(id: "lib")?.phoneNumber == "042-350-2221")
      #expect(map.fetchDetailsCallCount == 1)
    }

    // MARK: - Search

    @Test("A Korean word matches at every step of typing it", arguments: ["도", "도서", "도서고", "도서과", "도서관", "library"])
    func findsTheLibrary(query: String) async {
      defer { tearDownMapTestDependencies() }
      let viewModel = CampusMapViewModel()
      await viewModel.fetchPlaces()

      #expect(viewModel.search(query).map(\.id) == ["lib"])
    }

    @Test("The shuttle's road skips a stop that isn't among the places")
    func drawsTheRoadAroundAnUnknownStop() async {
      defer { tearDownMapTestDependencies() }
      map.timetable = OLEVTimetable(
        departures: [600], stops: [.init(placeID: "lib", offset: 0), .init(placeID: "gone", offset: 5)]
      )
      let viewModel = CampusMapViewModel()
      await viewModel.fetchPlaces()

      #expect(viewModel.olevTimetable.stops.count == 2)
      #expect(viewModel.olevStops.map(\.id) == ["lib"])
      #expect(viewModel.olevRoad(from: 0).map(\.latitude) == [36.37])
    }
  }
}
