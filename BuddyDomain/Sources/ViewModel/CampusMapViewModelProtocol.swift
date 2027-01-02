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
  /// Stays `.loaded` when loading it again fails, as the one from before is still of use.
  var olevTimetableState: OLEVTimetableState { get }
  /// Pinned place IDs, in the user's order; a new one goes last.
  var pinnedPlaceIDs: [String] { get }
  var userLocation: UserLocation { get }

  /// Loads the map and everything on it.
  func fetchPlaces() async
  /// Loads it again behind the map on screen, if it has been a while or the day has changed.
  func refreshIfNeeded() async
  /// Keeps `userLocation` up to date until the task is cancelled. Asks for permission the first time.
  func followLocation() async
  /// Loads the shuttle's timetable, such as again after a failure.
  func loadOLEVTimetable() async
  /// Fills in what only a place's own page says, such as its opening hours. Asks once per place, and
  /// again only after a failure.
  func loadDetails(for place: CampusPlace) async
  /// Whether a place's details were asked for and couldn't be loaded.
  func hasFailedDetails(of place: CampusPlace) -> Bool
  /// The quickest walk between two points, or nil when there is none.
  func walk(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> CampusRoute?
  /// The next good way between two points by shuttle, or nil when no bus is left today or
  /// none saves any walking.
  func olevTrip(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> OLEVTrip?
  func togglePin(_ place: CampusPlace)
  /// Puts the pinned places in the order of `ids`.
  func reorderPins(_ ids: [String])
  /// Today's menu at a cafeteria.
  func cafeteriaMenu(for place: CampusPlace) -> CafeteriaMenu?
  /// A cafeteria's menus for the week that starts with `date`.
  func cafeteriaWeek(for place: CampusPlace, from date: Date) -> [CafeteriaDay]
  /// Loads what is missing of the coming week's menus, at every cafeteria.
  func loadCafeteriaWeek() async
  func restaurantMenu(for place: CampusPlace) -> RestaurantMenu?
  /// What is known of a place's reviews.
  func reviews(for place: CampusPlace) -> PlaceReviews
  /// Loads a place's ratings and the first page of its reviews in the given order, or in the one
  /// they are already in. What is here stays until the new arrives.
  func loadReviews(for place: CampusPlace, sort: PlaceReviewSort?) async
  /// Adds the next page of reviews, if there is one.
  func loadMoreReviews(for place: CampusPlace) async
  /// Adds the user's upvote to a review, or takes it back.
  func toggleUpvote(_ review: PlaceReview) async
  /// Reports someone else's review to the admins.
  func reportReview(_ review: PlaceReview, reason: FeedReportType) async throws
  /// Posts a review of a place: 1...5 stars and, optionally, a few words and photos. Those
  /// can't be changed afterwards, only deleted. Like `rate` and `deleteReview`, returns once the server
  /// has saved it, and loads the place's reviews again after that.
  func writeReview(
    for place: CampusPlace,
    rating: Int,
    text: String,
    photos: [PlacePhoto]
  ) async throws
  /// Gives a place 1...5 stars and nothing else, or changes the ones the user gave it that way.
  func rate(_ place: CampusPlace, stars: Int) async throws
  func deleteReview(_ review: PlaceReview, for place: CampusPlace) async throws
}
