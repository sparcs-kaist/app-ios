//
//  MockCampusMapRepository.swift
//  BuddyTestSupport
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import BuddyDomain

public final class MockCampusMapRepository: CampusMapRepositoryProtocol, @unchecked Sendable {
  /// Called before the tiles are handed over, such as to hold them back.
  public var onFetchTiles: @Sendable () async -> Void = {}
  public var tilesResult: Result<CampusMapTiles, Error> = .success(
    CampusMapTiles(fileURL: URL(filePath: "/campus.pmtiles"), bounds: .init(west: 127.3, south: 36.3, east: 127.4, north: 36.4))
  )
  public var placesResult: Result<[CampusPlace], Error> = .success([])
  public var savedPlaces: [CampusPlace]?
  public var onFetchDetails: @Sendable () async -> Void = {}
  public var detailsResult: Result<CampusPlaceDetails, Error> = .success(CampusPlaceDetails())
  public var timetable: OLEVTimetable?
  /// Loading the timetable fails with this, until it is nil again.
  public var timetableError: Error?

  public private(set) var fetchTilesCallCount = 0
  public private(set) var fetchDetailsCallCount = 0

  public init() {}

  public func savedMap() async -> (tiles: CampusMapTiles, places: [CampusPlace])? {
    guard let savedPlaces, let tiles = try? tilesResult.get() else { return nil }
    return (tiles, savedPlaces)
  }

  public func savedLandmarks() async -> [CampusLandmark] { [] }

  public func fetchTiles() async throws -> CampusMapTiles {
    fetchTilesCallCount += 1
    await onFetchTiles()
    return try tilesResult.get()
  }

  public func fetchPlaces() async throws -> [CampusPlace] { try placesResult.get() }
  public func fetchLandmarks(withLight: Bool) async throws -> [CampusLandmark] { [] }

  public func fetchPlaceDetails(id: String) async throws -> CampusPlaceDetails {
    fetchDetailsCallCount += 1
    await onFetchDetails()
    return try detailsResult.get()
  }

  public func fetchOLEVTimetable(places: [CampusPlace]) async throws -> OLEVTimetable? {
    if let timetableError { throw timetableError }
    return timetable
  }

  public func fetchWalks(from start: CampusRoute.Point, to ends: [CampusRoute.Point]) async throws -> [CampusRoute?] {
    ends.map { _ in nil }
  }

  public func fetchDrive(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> CampusRoute? { nil }
  public func fetchCafeteriaMenus(for places: [CampusPlace], on date: Date) async throws -> [CafeteriaMenu] { [] }
}
