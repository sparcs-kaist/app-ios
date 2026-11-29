//
//  CampusMapViewModel.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation
import Observation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMapViewModel")

/// Loads places from the locations API. Menus, reviews and the OLEV timetable have no API yet and
/// still come from mock data; so do the places when no repository is registered, as in previews.
@MainActor
@Observable
public final class CampusMapViewModel: CampusMapViewModelProtocol {
  // MARK: - Properties
  public var state: CampusMapViewState = .loading
  public var places: [CampusPlace] = []
  public var olevTimetable: OLEVTimetable = .mock
  public var pinnedPlaceIDs: [String] = ["N11", "OV3", "wellchai", "tom-n-toms"]
  public let currentLatitude: Double = CampusPlace.mockCurrentLatitude
  public let currentLongitude: Double = CampusPlace.mockCurrentLongitude

  @ObservationIgnored private let cafeteriaMenus = CafeteriaMenu.mockList
  @ObservationIgnored private let restaurantMenus = RestaurantMenu.mockList
  private var reviewsByPlaceID = Dictionary(grouping: PlaceReview.mockList, by: \.placeID)
  /// Places whose details have been merged into `places`, so they are fetched once.
  @ObservationIgnored private var detailedPlaceIDs: Set<String> = []

  public init() {}

  // MARK: - Dependencies
  @ObservationIgnored @Injected(
    \.campusPlaceRepository
  ) private var campusPlaceRepository: CampusPlaceRepositoryProtocol?

  // MARK: - Functions
  public func fetchPlaces() async {
    guard let campusPlaceRepository else {
      places = CampusPlace.mockList
      state = .loaded
      return
    }

    do {
      places = try await campusPlaceRepository.fetchPlaces()
      detailedPlaceIDs = []
      state = .loaded
    } catch {
      logger.error("Failed to fetch campus places: \(error.localizedDescription, privacy: .public)")
      state = .error(message: error.localizedDescription)
    }
  }

  public func fetchDetails(of place: CampusPlace) async {
    guard let campusPlaceRepository, place.locationID != nil,
          detailedPlaceIDs.insert(place.id).inserted else { return }

    do {
      let detailed = try await campusPlaceRepository.fetchDetails(of: place)
      if let index = places.firstIndex(where: { $0.id == place.id }) {
        places[index] = detailed
      }
    } catch {
      detailedPlaceIDs.remove(place.id)
      logger.error("Failed to fetch campus place \(place.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
    }
  }

  public func togglePin(_ place: CampusPlace) {
    if let index = pinnedPlaceIDs.firstIndex(of: place.id) {
      pinnedPlaceIDs.remove(at: index)
    } else {
      pinnedPlaceIDs.append(place.id)
    }
  }

  public func cafeteriaMenu(for place: CampusPlace) -> CafeteriaMenu? {
    cafeteriaMenus.first { $0.placeID == place.id }
  }

  public func restaurantMenu(for place: CampusPlace) -> RestaurantMenu? {
    restaurantMenus.first { $0.placeID == place.id }
  }

  public func reviews(for place: CampusPlace) -> [PlaceReview] {
    (reviewsByPlaceID[place.id] ?? []).sorted { $0.createdAt > $1.createdAt }
  }

  public func toggleUpvote(_ review: PlaceReview) {
    guard let index = reviewsByPlaceID[review.placeID]?.firstIndex(where: { $0.id == review.id }) else { return }
    let isUpvoted = !review.isUpvoted
    reviewsByPlaceID[review.placeID]?[index].isUpvoted = isUpvoted
    reviewsByPlaceID[review.placeID]?[index].upvotes += isUpvoted ? 1 : -1
  }

  public func writeReview(for place: CampusPlace, rating: Int, text: String, photos: [PlacePhoto]) {
    var reviews = reviewsByPlaceID[place.id] ?? []
    let existing = reviews.firstIndex(where: \.isMine)
    let review = PlaceReview(
      id: existing.map { reviews[$0].id } ?? UUID().uuidString,
      placeID: place.id,
      authorName: String(localized: "You", bundle: .module),
      rating: min(max(rating, 1), 5),
      text: text.trimmingCharacters(in: .whitespacesAndNewlines),
      createdAt: .now,
      photos: photos,
      upvotes: existing.map { reviews[$0].upvotes } ?? 0,
      isUpvoted: existing.map { reviews[$0].isUpvoted } ?? false,
      isMine: true
    )
    if let existing {
      reviews[existing] = review
    } else {
      reviews.append(review)
    }
    reviewsByPlaceID[place.id] = reviews
  }

  public func deleteReview(for place: CampusPlace) {
    reviewsByPlaceID[place.id]?.removeAll(where: \.isMine)
  }
}
