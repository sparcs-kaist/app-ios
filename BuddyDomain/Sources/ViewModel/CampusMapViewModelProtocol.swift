//
//  CampusMapViewModelProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import CoreLocation

@MainActor
public protocol CampusMapViewModelProtocol: Observable {
  var state: CampusMapViewState { get }
  var places: [CampusPlace] { get }
  var olevTimetable: OLEVTimetable { get }
  /// Pinned place IDs, in the order they were pinned.
  var pinnedPlaceIDs: [String] { get }
  /// The device's location while some place on the map is within
  /// `Constants.campusMapNearbyPlaceRadius` of it; `nil` without permission or farther away, when
  /// the map shows no blue dot and no distances.
  var deviceLocation: CLLocation? { get }

  func fetchPlaces() async
  /// Loads what the place list leaves out, such as keywords and a summary, and updates `places`.
  func fetchDetails(of place: CampusPlace) async
  /// Asks for location permission and follows the device's location until the task is cancelled.
  func trackLocation() async
  func togglePin(_ place: CampusPlace)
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
