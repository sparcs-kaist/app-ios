//
//  CampusMapRepositoryProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

public protocol CampusMapRepositoryProtocol: Sendable {
  /// The map as last seen, from this device alone. Nil unless all of it is here.
  func savedMap() async -> (tiles: CampusMapTiles, places: [CampusPlace])?
  /// The saved map's 3D landmarks, with as much of their light as is here, from this device alone.
  func savedLandmarks() async -> [CampusLandmark]
  /// The active release's tiles, downloaded once and kept. Without a connection, the last ones.
  func fetchTiles() async throws -> CampusMapTiles
  func fetchPlaces() async throws -> [CampusPlace]
  /// The active release's 3D landmarks, downloaded once and kept. Those that can't be are left out.
  /// Their light and materials are worth twice the models, so the models can be had first.
  func fetchLandmarks(withLight: Bool) async throws -> [CampusLandmark]
  func fetchPlaceDetails(id: String) async throws -> CampusPlaceDetails
  /// The shuttle's timetable and its road between the stops among `places`. Nil when no OLEV route is running.
  func fetchOLEVTimetable(places: [CampusPlace]) async throws -> OLEVTimetable?
  /// The quickest walk from a point to each of `ends`, found on this device; nil where there is none.
  func fetchWalks(from start: CampusRoute.Point, to ends: [CampusRoute.Point]) async throws -> [CampusRoute?]
  /// The quickest drive between two points, found on this device without regard to traffic. Nil where
  /// there is none, or where the map doesn't reach.
  func fetchDrive(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> CampusRoute?
  /// A day's menus at the cafeterias among `places`, without those that have nothing up for it.
  func fetchCafeteriaMenus(for places: [CampusPlace], on date: Date) async throws -> [CafeteriaMenu]
}
