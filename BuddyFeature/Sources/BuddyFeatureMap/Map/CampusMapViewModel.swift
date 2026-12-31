//
//  CampusMapViewModel.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation
import Observation
import BuddyDomain
import Factory
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// The map, its places, the shuttle and the menus come from Buddy's backend. Two things don't yet:
/// reviews, which last until the app quits until there is an API for them, and the user's location.
@MainActor
@Observable
public final class CampusMapViewModel: CampusMapViewModelProtocol {
  // MARK: - Properties
  public var state: CampusMapViewState = .loading
  public var tiles: CampusMapTiles?
  public var places: [CampusPlace] = []
  public var landmarks: [CampusLandmark] = []
  public var olevTimetable: OLEVTimetable = .empty
  public var pinnedPlaceIDs: [String] = UserDefaults.standard.stringArray(forKey: pinnedPlacesKey) ?? [] {
    didSet { UserDefaults.standard.set(pinnedPlaceIDs, forKey: Self.pinnedPlacesKey) }
  }
  public let currentLatitude: Double = CampusPlace.mockCurrentLatitude
  public let currentLongitude: Double = CampusPlace.mockCurrentLongitude

  private var cafeteriaMenus: [CafeteriaMenu] = []
  private var restaurantMenus: [RestaurantMenu] = []
  private var reviewsByPlaceID: [String: [PlaceReview]] = [:]

  private static let pinnedPlacesKey = "map.pinnedPlaces"
  /// Places whose details are here or on their way.
  @ObservationIgnored private var detailedPlaceIDs: Set<String> = []
  /// The details seen so far, which a refreshed list of places comes without.
  @ObservationIgnored private var details: [String: CampusPlaceDetails] = [:]
  @ObservationIgnored private var isFetching = false
  @ObservationIgnored private var isFetchingLandmarks = false
  /// When everything last arrived, or nil if something didn't.
  @ObservationIgnored private var lastFetch: Date?
  private static let refreshInterval: TimeInterval = 30 * 60

  @ObservationIgnored @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  public init() {}

  // MARK: - Functions
  public func fetchPlaces() async {
    guard !isFetching else { return }
    state = .loading
    // A slow connection shouldn't keep a map that is already here from showing.
    await showSavedMap()
    do {
      try await load()
      state = .loaded
    } catch {
      guard state != .loaded else {
        // What is on screen is still worth showing.
        logger.error("Map not refreshed: \(error.localizedDescription, privacy: .public)")
        return
      }
      // Left before it loaded: still to be loaded, rather than failed.
      guard !Task.isCancelled else { return }
      logger.error("Map unavailable: \(error.localizedDescription, privacy: .public)")
      state = .error(message: error.localizedDescription)
      return
    }
    await loadRest()
  }

  public func refreshIfNeeded() async {
    guard state == .loaded, !isFetching else { return }
    if let lastFetch, Calendar.current.isDateInToday(lastFetch), -lastFetch.timeIntervalSinceNow < Self.refreshInterval { return }
    do {
      try await load()
    } catch {
      // What is on screen is still worth showing.
      logger.error("Map not refreshed: \(error.localizedDescription, privacy: .public)")
      return
    }
    await loadRest()
  }

  /// Shows the map as last seen, if it was, until `load()` brings what has changed.
  private func showSavedMap() async {
    isFetching = true
    defer { isFetching = false }
    guard let saved = await campusMapRepository?.savedMap() else { return }
    tiles = saved.tiles
    places = saved.places
    state = .loaded
    if landmarks.isEmpty { landmarks = await campusMapRepository?.savedLandmarks() ?? [] }
  }

  /// What the map can't do without.
  private func load() async throws {
    guard let campusMapRepository else { throw CocoaError(.featureUnsupported) }
    isFetching = true
    defer { isFetching = false }
    async let tiles = campusMapRepository.fetchTiles()
    async let places = campusMapRepository.fetchPlaces()
    let (newTiles, newPlaces) = try await (tiles, places)
    if self.tiles != newTiles { self.tiles = newTiles }
    // The place on screen keeps its details; any place opened from now on is asked for again.
    self.places = newPlaces.map { place in details[place.id].map(place.adding) ?? place }
    detailedPlaceIDs = []
  }

  /// The map is worth showing without these.
  private func loadExtras() async {
    guard let campusMapRepository else { return }
    isFetching = true
    defer { isFetching = false }
    async let timetable = campusMapRepository.fetchOLEVTimetable(places: places)
    async let menus = campusMapRepository.fetchCafeteriaMenus(for: places)
    var isComplete = true
    do {
      olevTimetable = try await timetable ?? .empty
    } catch {
      isComplete = false
      logger.error("Shuttle timetable unavailable: \(error.localizedDescription, privacy: .public)")
    }
    do {
      cafeteriaMenus = try await menus
    } catch {
      isComplete = false
      logger.error("Cafeteria menus unavailable: \(error.localizedDescription, privacy: .public)")
    }
    // With something missing, such as offline, the next return to the map tries again.
    lastFetch = isComplete ? .now : nil
  }

  /// What goes with the map. Neither waits for the other: the landmarks are some 17 MB the first time.
  private func loadRest() async {
    async let extras: Void = loadExtras()
    async let landmarks: Void = loadLandmarks()
    _ = await (extras, landmarks)
  }

  private func loadLandmarks() async {
    guard let campusMapRepository, !isFetchingLandmarks else { return }
    isFetchingLandmarks = true
    defer { isFetchingLandmarks = false }
    do {
      // Plain ones are better than the gaps they leave in the map. Those that haven't changed keep their light.
      let plain = try await campusMapRepository.fetchLandmarks(withLight: false)
      if landmarks.map(\.modelURL) != plain.map(\.modelURL) {
        let shown = Dictionary(landmarks.map { ($0.modelURL, $0) }, uniquingKeysWith: { first, _ in first })
        landmarks = plain.map { shown[$0.modelURL] ?? $0 }
      }
      let lit = try await campusMapRepository.fetchLandmarks(withLight: true)
      if landmarks != lit { landmarks = lit }
    } catch {
      logger.error("Landmarks unavailable: \(error.localizedDescription, privacy: .public)")
    }
  }

  public func loadDetails(for place: CampusPlace) async {
    guard let campusMapRepository, detailedPlaceIDs.insert(place.id).inserted else { return }
    do {
      let details = try await campusMapRepository.fetchPlaceDetails(id: place.id)
      self.details[place.id] = details
      guard let index = places.firstIndex(where: { $0.id == place.id }) else { return }
      places[index] = places[index].adding(details)
      if let menu = details.menu {
        restaurantMenus.removeAll { $0.placeID == place.id }
        restaurantMenus.append(menu)
      }
    } catch {
      // Asked again the next time the place is shown.
      detailedPlaceIDs.remove(place.id)
      logger.error("Place details unavailable: \(error.localizedDescription, privacy: .public)")
    }
  }

  public func walk(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> CampusRoute? {
    try await walks(from: start, to: [end]).first ?? nil
  }

  public func olevTrip(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> OLEVTrip? {
    let timetable = olevTimetable
    let stops = timetable.stops.map { stop in places.first { $0.id == stop.placeID } }
    // Every stop has a place, but should one go missing, the rest still take passengers.
    let points = stops.compactMap { $0.map { CampusRoute.Point(latitude: $0.latitude, longitude: $0.longitude) } }
    async let walksFromStart = walks(from: start, to: points + [end])
    async let walksFromEnd = walks(from: end, to: points)
    var toStops = try await walksFromStart[...], fromStops = try await walksFromEnd[...]
    let directWalk = toStops.popLast() ?? nil
    let walksToStops = stops.map { $0 == nil ? nil : toStops.popFirst() ?? nil }
    let walksFromStops = stops.map { $0 == nil ? nil : (fromStops.popFirst() ?? nil)?.reversed }

    guard let ride = timetable.quickestRide(
      from: .now,
      walksToStops: walksToStops.map { $0?.duration },
      walksFromStops: walksFromStops.map { $0?.duration },
      directWalk: directWalk?.duration
    ), let walkToStop = walksToStops[ride.boardingStop], let walkFromStop = walksFromStops[ride.alightingStop] else { return nil }
    return OLEVTrip(walkToStop: walkToStop, ride: ride, walkFromStop: walkFromStop)
  }

  private func walks(from start: CampusRoute.Point, to ends: [CampusRoute.Point]) async throws -> [CampusRoute?] {
    guard let campusMapRepository else { throw CocoaError(.featureUnsupported) }
    do {
      return try await campusMapRepository.fetchWalks(from: start, to: ends)
    } catch {
      logger.error("Directions unavailable: \(error.localizedDescription, privacy: .public)")
      throw error
    }
  }

  public func togglePin(_ place: CampusPlace) {
    if let index = pinnedPlaceIDs.firstIndex(of: place.id) {
      pinnedPlaceIDs.remove(at: index)
    } else {
      pinnedPlaceIDs.append(place.id)
    }
  }

  public func reorderPins(_ ids: [String]) {
    // A pin the map has no place for right now isn't on screen to be put in order, but is kept.
    pinnedPlaceIDs = ids + pinnedPlaceIDs.filter { !ids.contains($0) }
  }

  public func cafeteriaMenu(for place: CampusPlace) -> CafeteriaMenu? {
    // A menu is for its day only; yesterday's is worse than none.
    cafeteriaMenus.first { $0.placeID == place.id && Calendar.current.isDateInToday($0.date) }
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
