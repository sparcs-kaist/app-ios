//
//  CampusMapViewModelProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI

@MainActor
public protocol CampusMapViewModelProtocol: Observable {
  var state: CampusMapViewState { get }
  /// Set once `state` is `.loaded`.
  var tiles: CampusMapTiles? { get }
  var places: [CampusPlace] { get }
  /// The buildings and sculptures shown in 3D; empty until they are here.
  var landmarks: [CampusLandmark] { get }
  var olevTimetable: OLEVTimetable { get }
  /// Pinned place IDs, in the user's order; a new one goes last.
  var pinnedPlaceIDs: [String] { get }
  var currentLatitude: Double { get }
  var currentLongitude: Double { get }

  /// Loads the map and everything on it.
  func fetchPlaces() async
  /// Loads it again behind the map on screen, if it has been a while or the day has changed.
  func refreshIfNeeded() async
  /// Fills in what only a place's own page says, such as its opening hours. Asks once per place.
  func loadDetails(for place: CampusPlace) async
  /// The quickest walk between two points, or nil when there is none.
  func walk(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> CampusRoute?
  /// The next good way between two points by shuttle, or nil when no bus is left today or
  /// none saves any walking.
  func olevTrip(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> OLEVTrip?
  func togglePin(_ place: CampusPlace)
  /// Puts the pinned places in the order of `ids`.
  func reorderPins(_ ids: [String])
  func cafeteriaMenu(for place: CampusPlace) -> CafeteriaMenu?
  func restaurantMenu(for place: CampusPlace) -> RestaurantMenu?
  /// Newest first.
  func reviews(for place: CampusPlace) -> [PlaceReview]
  /// Adds the user's upvote to a review, or takes it back.
  func toggleUpvote(_ review: PlaceReview)
  /// Posts the user's own review of a place: 1...5 stars and, optionally, a few words and photos.
  /// A user has one review of a place, so writing again replaces it, photos included.
  func writeReview(for place: CampusPlace, rating: Int, text: String, photos: [PlacePhoto])
  func deleteReview(for place: CampusPlace)
}
