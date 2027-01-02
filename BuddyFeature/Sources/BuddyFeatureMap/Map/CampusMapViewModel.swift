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

/// Everything on the map comes from Buddy's backend, except the user's location, which never leaves this device.
@MainActor
@Observable
public final class CampusMapViewModel: CampusMapViewModelProtocol {
  // MARK: - Properties
  public var state: CampusMapViewState = .loading
  public var tiles: CampusMapTiles?
  public var places: [CampusPlace] = []
  public var landmarks: [CampusLandmark] = []
  public var olevTimetable: OLEVTimetable = .empty
  public private(set) var olevTimetableState: OLEVTimetableState = .loading
  public private(set) var pinnedPlaceIDs: [String] = []
  public private(set) var userLocation: UserLocation = .locating

  /// By the start of their day on campus.
  private var cafeteriaMenus: [Date: [CafeteriaMenu]] = [:]
  /// Days whose menus couldn't be loaded.
  private var failedMenuDays: Set<Date> = []
  private var restaurantMenus: [RestaurantMenu] = []
  private var reviewsByPlaceID: [String: PlaceReviews] = [:]

  /// Days whose menus are as new as the map. Older ones stay until they are asked for again.
  @ObservationIgnored private var freshMenuDays: Set<Date> = []
  /// Waits for the user to be done pinning before sending it.
  @ObservationIgnored private var pinSync: Task<Void, Never>?
  /// The shuttle's timetable on its way.
  @ObservationIgnored private var timetableRequest: Task<Void, Never>?
  /// Whether the timetable couldn't be loaded the last time it was asked for.
  @ObservationIgnored private var isTimetableStale = false
  /// The last reload to follow a change of the user's own to a place's reviews.
  @ObservationIgnored private(set) var reviewReload: Task<Void, Never>?
  /// Places whose details are as new as the map.
  @ObservationIgnored private var detailedPlaceIDs: Set<String> = []
  /// Details on their way, by the place's ID.
  @ObservationIgnored private var detailRequests: [String: Task<Void, Never>] = [:]
  /// Places whose details couldn't be loaded.
  private var failedDetailIDs: Set<String> = []
  /// The details seen so far, which a refreshed list of places comes without.
  @ObservationIgnored private var details: [String: CampusPlaceDetails] = [:]
  /// Counts the times a place's reviews were asked for, by its ID. Only the last one's answer is used.
  @ObservationIgnored private var reviewLoads: [String: Int] = [:]
  /// Counts the user's own changes to a place's reviews. An answer asked for before one may lack it.
  @ObservationIgnored private var reviewChanges: [String: Int] = [:]
  /// Pages of reviews on their way.
  @ObservationIgnored private var loadingCursors: Set<String> = []
  /// Reviews whose upvote is on its way to the server.
  @ObservationIgnored private var votingReviewIDs: Set<String> = []
  /// What the server calls the photos already uploaded, by the ID they were attached with, so that
  /// posting again after a failure doesn't upload them twice.
  @ObservationIgnored private var uploadedPhotoIDs: [String: String] = [:]
  /// The map's own load, and that of everything but the landmarks.
  @ObservationIgnored private var fetching: Task<Void, Never>?
  @ObservationIgnored private var isFetchingLandmarks = false
  /// When everything last arrived, or nil if something didn't.
  @ObservationIgnored private var lastFetch: Date?
  private static let refreshInterval: TimeInterval = 30 * 60

  @ObservationIgnored @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?
  @ObservationIgnored @Injected(\.pinnedPlaceRepository) private var pinnedPlaceRepository: PinnedPlaceRepositoryProtocol?
  @ObservationIgnored @Injected(\.placeReviewRepository) private var placeReviewRepository: PlaceReviewRepositoryProtocol?

  @ObservationIgnored @Injected(\.locationService) private var locationService: LocationServiceProtocol?
  @ObservationIgnored @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  public init() {
    pinnedPlaceIDs = pinnedPlaceRepository?.placeIDs ?? []
  }

  // MARK: - Functions
  public func fetchPlaces() async {
    await fetch { [self] in
      syncPins()
      state = .loading
      // A slow connection shouldn't keep a map that is already here from showing.
      await showSavedMap()
      do {
        try await load()
        state = .loaded
      } catch {
        logger.error("Map not loaded: \(error.localizedDescription, privacy: .public)")
        // What is on screen is still worth showing.
        if state != .loaded { state = .error(message: error.localizedDescription) }
        throw error
      }
    }
  }

  public func refreshIfNeeded() async {
    // Another device may have changed them at any time.
    syncPins()
    guard state == .loaded, fetching == nil else { return }
    if let lastFetch, Calendar.kaist.isDateInToday(lastFetch), -lastFetch.timeIntervalSinceNow < Self.refreshInterval { return }
    await fetch { [self] in
      do {
        try await load()
      } catch {
        // What is on screen is still worth showing.
        logger.error("Map not refreshed: \(error.localizedDescription, privacy: .public)")
        throw error
      }
    }
  }

  /// Runs `load`, then loads what goes with the map, one at a time: asked again meanwhile, it waits for
  /// the one under way. That one isn't tied to the view that asked, which may leave and come back.
  private func fetch(_ load: @escaping @MainActor () async throws -> Void) async {
    if let fetching { return await fetching.value }
    let task = Task {
      guard (try? await load()) != nil else {
        // Nobody asks for the timetable now, which a saved map would wait for in vain.
        if olevTimetableState == .loading, timetableRequest == nil { olevTimetableState = .failed }
        fetching = nil
        return
      }
      // Neither waits for the other: the landmarks are some 17 MB the first time.
      async let landmarks: Void = loadLandmarks()
      await loadExtras()
      fetching = nil
      await landmarks
    }
    fetching = task
    await task.value
  }

  /// Shows the map as last seen, if it was, until `load()` brings what has changed.
  private func showSavedMap() async {
    guard let saved = await campusMapRepository?.savedMap() else { return }
    tiles = saved.tiles
    places = saved.places
    state = .loaded
    if landmarks.isEmpty { landmarks = await campusMapRepository?.savedLandmarks() ?? [] }
  }

  /// What the map can't do without.
  private func load() async throws {
    guard let campusMapRepository else { throw CocoaError(.featureUnsupported) }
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
    async let timetable: Void = loadOLEVTimetable()
    let today = Calendar.kaist.startOfDay(for: .now)
    freshMenuDays = []
    cafeteriaMenus = cafeteriaMenus.filter { $0.key >= today }
    async let menus = campusMapRepository.fetchCafeteriaMenus(for: places, on: today)
    var isComplete = true
    do {
      cafeteriaMenus[today] = try await menus
      freshMenuDays.insert(today)
      failedMenuDays.remove(today)
    } catch {
      isComplete = false
      failedMenuDays.insert(today)
      logger.error("Cafeteria menus unavailable: \(error.localizedDescription, privacy: .public)")
    }
    await timetable
    // With something missing, such as offline, the next return to the map tries again.
    lastFetch = isComplete && !isTimetableStale ? .now : nil
  }

  public func loadOLEVTimetable() async {
    if let timetableRequest { return await timetableRequest.value }
    guard let campusMapRepository else { return }
    if olevTimetableState == .failed { olevTimetableState = .loading }
    // Not tied to the view that asked, which may leave before it arrives.
    let request = Task {
      defer { timetableRequest = nil }
      do {
        olevTimetable = try await campusMapRepository.fetchOLEVTimetable(places: places) ?? .empty
        olevTimetableState = .loaded
        isTimetableStale = false
      } catch {
        if olevTimetableState != .loaded { olevTimetableState = .failed }
        isTimetableStale = true
        logger.error("Shuttle timetable unavailable: \(error.localizedDescription, privacy: .public)")
      }
    }
    timetableRequest = request
    await request.value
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

  public func followLocation() async {
    guard let locationService else { return }
    for await location in locationService.updates() where location != userLocation {
      userLocation = location
    }
  }

  public func loadDetails(for place: CampusPlace) async {
    if let request = detailRequests[place.id] { return await request.value }
    guard let campusMapRepository, !detailedPlaceIDs.contains(place.id) else { return }
    failedDetailIDs.remove(place.id)
    // Not tied to whoever asks first: a row of a list may be gone by the time the place's page wants them.
    let request = Task {
      defer { detailRequests[place.id] = nil }
      do {
        show(try await campusMapRepository.fetchPlaceDetails(id: place.id), of: place.id)
      } catch {
        // Asked again the next time the place is shown, or when the user says so.
        failedDetailIDs.insert(place.id)
        logger.error("Place details unavailable: \(error.localizedDescription, privacy: .public)")
      }
    }
    detailRequests[place.id] = request
    await request.value
  }

  private func show(_ details: CampusPlaceDetails, of id: String) {
    self.details[id] = details
    detailedPlaceIDs.insert(id)
    guard let index = places.firstIndex(where: { $0.id == id }) else { return }
    places[index] = places[index].adding(details)
    if let menu = details.menu {
      restaurantMenus.removeAll { $0.placeID == id }
      restaurantMenus.append(menu)
    }
  }

  public func hasFailedDetails(of place: CampusPlace) -> Bool {
    // The ones from before are still worth showing.
    failedDetailIDs.contains(place.id) && details[place.id] == nil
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

  // MARK: - Pins
  public func togglePin(_ place: CampusPlace) {
    if let index = pinnedPlaceIDs.firstIndex(of: place.id) {
      pinnedPlaceIDs.remove(at: index)
      analyticsService?.logEvent(CampusMapViewEvent.placeUnpinned)
    } else {
      pinnedPlaceIDs.append(place.id)
      analyticsService?.logEvent(CampusMapViewEvent.placePinned)
    }
    savePins()
  }

  public func reorderPins(_ ids: [String]) {
    // A pin the map has no place for right now isn't on screen to be put in order, but is kept.
    pinnedPlaceIDs = ids + pinnedPlaceIDs.filter { !ids.contains($0) }
    savePins()
  }

  private func savePins() {
    pinnedPlaceRepository?.save(pinnedPlaceIDs)
    syncPins(after: .seconds(1))
  }

  private func syncPins(after delay: Duration = .zero) {
    pinSync?.cancel()
    pinSync = Task {
      guard let pinnedPlaceRepository, (try? await Task.sleep(for: delay)) != nil else { return }
      do {
        try await pinnedPlaceRepository.sync()
      } catch {
        // Kept on this device, and tried again the next time the map is shown.
        logger.error("Pinned places not synced: \(error.localizedDescription, privacy: .public)")
      }
      if pinnedPlaceIDs != pinnedPlaceRepository.placeIDs { pinnedPlaceIDs = pinnedPlaceRepository.placeIDs }
    }
  }

  public func cafeteriaMenu(for place: CampusPlace) -> CafeteriaMenu? {
    // A menu is for its day only; yesterday's is worse than none.
    cafeteriaMenus[Calendar.kaist.startOfDay(for: .now)]?.first { $0.placeID == place.id }
  }

  public func cafeteriaWeek(for place: CampusPlace, from date: Date) -> [CafeteriaDay] {
    CafeteriaDay.week(from: date).map { day in
      if let menus = cafeteriaMenus[day] {
        CafeteriaDay(date: day, menu: .loaded(menus.first { $0.placeID == place.id }))
      } else {
        CafeteriaDay(date: day, menu: failedMenuDays.contains(day) ? .failed : .loading)
      }
    }
  }

  public func loadCafeteriaWeek() async {
    guard let campusMapRepository else { return }
    let days = CafeteriaDay.week(from: .now).filter { !freshMenuDays.contains($0) }
    failedMenuDays.subtract(days)
    let places = places
    await withTaskGroup(of: (Date, Result<[CafeteriaMenu], any Error>).self) { group in
      for day in days {
        group.addTask {
          do {
            return (day, .success(try await campusMapRepository.fetchCafeteriaMenus(for: places, on: day)))
          } catch {
            return (day, .failure(error))
          }
        }
      }
      for await (day, result) in group {
        switch result {
        case .success(let menus):
          cafeteriaMenus[day] = menus
          freshMenuDays.insert(day)
          failedMenuDays.remove(day)
        case .failure(let error):
          // Left before it loaded: asked for again the next time a cafeteria is shown.
          guard !Task.isCancelled else { continue }
          logger.error("Cafeteria menus unavailable: \(error.localizedDescription, privacy: .public)")
          failedMenuDays.insert(day)
        }
      }
    }
  }

  public func restaurantMenu(for place: CampusPlace) -> RestaurantMenu? {
    restaurantMenus.first { $0.placeID == place.id }
  }

  // MARK: - Reviews
  public func reviews(for place: CampusPlace) -> PlaceReviews {
    reviewsByPlaceID[place.id] ?? PlaceReviews(of: place)
  }

  public func loadReviews(for place: CampusPlace, sort: PlaceReviewSort?) async {
    guard let placeReviewRepository else { return }
    let load = (reviewLoads[place.id] ?? 0) + 1
    reviewLoads[place.id] = load
    let shown = reviews(for: place)
    let sort = sort ?? shown.sort
    var asked = shown
    asked.sort = sort
    if asked.phase == .failed { asked.phase = .loading }
    if sort != shown.sort {
      // The next page of the old order is of no use to the new one.
      asked.nextCursor = nil
      asked.hasNextPageFailed = false
    }
    reviewsByPlaceID[place.id] = asked

    while true {
      let changes = reviewChanges[place.id]
      async let summary = placeReviewRepository.fetchSummary(placeID: place.id)
      async let listed = placeReviewRepository.fetchReviews(placeID: place.id, filter: .written, sort: sort, cursor: nil)
      async let mine = placeReviewRepository.fetchReviews(placeID: place.id, filter: .mine, sort: .recent, cursor: nil)
      async let withPhotos = placeReviewRepository.fetchReviews(
        placeID: place.id, filter: .withPhotos, sort: .recent, cursor: nil
      )
      do {
        let (newSummary, newListed, newMine, newWithPhotos) = try await (summary, listed, mine, withPhotos)
        // They were asked for again in the meantime, maybe in another order.
        guard reviewLoads[place.id] == load else { return }
        // The user has changed something since, which these may not have.
        guard reviewChanges[place.id] == changes else { continue }
        var reviews = self.reviews(for: place)
        reviews.summary = newSummary
        reviews.isSummaryKnown = true
        reviews.listed = keepingVotes(newListed.reviews, in: reviews.listed)
        reviews.nextCursor = newListed.nextCursor
        reviews.hasNextPageFailed = false
        reviews.mine = keepingVotes(newMine.reviews, in: reviews.mine)
        reviews.isMineKnown = true
        reviews.photos = newWithPhotos.reviews.flatMap(\.photos)
        reviews.phase = .loaded
        reviewsByPlaceID[place.id] = reviews
      } catch {
        guard reviewLoads[place.id] == load else { return }
        // Left before they loaded: asked for again the next time the place is shown.
        guard !Task.isCancelled else { return }
        logger.error("Reviews unavailable: \(error.localizedDescription, privacy: .public)")
        // Those on screen in the order asked for are still worth showing.
        if asked.phase == .loading || sort != shown.sort { reviewsByPlaceID[place.id]?.phase = .failed }
      }
      return
    }
  }

  /// Loads a place's reviews again after the user changed them, without keeping the user waiting:
  /// the change is saved by then.
  private func reloadReviews(for place: CampusPlace) {
    reviewReload = Task { await loadReviews(for: place, sort: nil) }
  }

  public func loadMoreReviews(for place: CampusPlace) async {
    guard let placeReviewRepository, let reviews = reviewsByPlaceID[place.id], let cursor = reviews.nextCursor,
          loadingCursors.insert(cursor).inserted else { return }
    defer { loadingCursors.remove(cursor) }
    reviewsByPlaceID[place.id]?.hasNextPageFailed = false
    do {
      let page = try await placeReviewRepository.fetchReviews(
        placeID: place.id, filter: .written, sort: reviews.sort, cursor: cursor
      )
      // The list may have been loaded again meanwhile, and no longer end where this page starts.
      guard let current = reviewsByPlaceID[place.id], current.nextCursor == cursor else { return }
      // An upvote can move a review onto a later page than the one it was already on.
      let shown = Set(current.listed.map(\.id))
      reviewsByPlaceID[place.id]?.listed += page.reviews.filter { !shown.contains($0.id) }
      reviewsByPlaceID[place.id]?.nextCursor = page.nextCursor
    } catch {
      logger.error("More reviews unavailable: \(error.localizedDescription, privacy: .public)")
      guard reviewsByPlaceID[place.id]?.nextCursor == cursor else { return }
      reviewsByPlaceID[place.id]?.hasNextPageFailed = true
    }
  }

  /// An upvote still on its way to the server isn't in what the server says.
  private func keepingVotes(_ reviews: [PlaceReview], in shown: [PlaceReview]) -> [PlaceReview] {
    reviews.map { review in
      guard votingReviewIDs.contains(review.id), let local = shown.first(where: { $0.id == review.id }) else { return review }
      var review = review
      review.isUpvoted = local.isUpvoted
      review.upvotes = local.upvotes
      return review
    }
  }

  /// Keeps what the user just changed from being undone by reviews asked for before it.
  private func noteChange(toReviewsOf placeID: String) {
    reviewChanges[placeID, default: 0] += 1
  }

  public func toggleUpvote(_ review: PlaceReview) async {
    guard let placeReviewRepository, votingReviewIDs.insert(review.id).inserted else { return }
    defer { votingReviewIDs.remove(review.id) }
    let isUpvoted = !review.isUpvoted
    setUpvote(on: review, isUpvoted: isUpvoted, upvotes: review.upvotes + (isUpvoted ? 1 : -1))
    do {
      let upvotes = try await placeReviewRepository.setUpvote(reviewID: review.id, isUpvoted: isUpvoted)
      setUpvote(on: review, isUpvoted: isUpvoted, upvotes: upvotes)
      analyticsService?.logEvent(CampusMapViewEvent.reviewUpvoteToggled(isOn: isUpvoted))
    } catch {
      logger.error("Upvote not saved: \(error.localizedDescription, privacy: .public)")
      setUpvote(on: review, isUpvoted: review.isUpvoted, upvotes: review.upvotes)
    }
  }

  private func setUpvote(on review: PlaceReview, isUpvoted: Bool, upvotes: Int) {
    noteChange(toReviewsOf: review.placeID)
    guard var reviews = reviewsByPlaceID[review.placeID] else { return }
    for list in [\PlaceReviews.listed, \PlaceReviews.mine] {
      guard let index = reviews[keyPath: list].firstIndex(where: { $0.id == review.id }) else { continue }
      reviews[keyPath: list][index].isUpvoted = isUpvoted
      reviews[keyPath: list][index].upvotes = upvotes
    }
    reviewsByPlaceID[review.placeID] = reviews
  }

  public func reportReview(_ review: PlaceReview, reason: FeedReportType) async throws {
    guard let placeReviewRepository else { throw CocoaError(.featureUnsupported) }
    do {
      try await placeReviewRepository.reportReview(id: review.id, reason: reason)
      analyticsService?.logEvent(CampusMapViewEvent.reviewReported)
    } catch {
      logger.error("Review not reported: \(error.localizedDescription, privacy: .public)")
      throw error
    }
  }

  public func writeReview(
    for place: CampusPlace,
    rating: Int,
    text: String,
    photos: [PlacePhoto]
  ) async throws {
    guard let placeReviewRepository else { throw CocoaError(.featureUnsupported) }
    let draft = PlaceReviewDraft(
      rating: min(max(rating, 1), 5),
      text: text.trimmingCharacters(in: .whitespacesAndNewlines),
      photoIDs: try await upload(photos)
    )
    let review = try await placeReviewRepository.createReview(placeID: place.id, draft: draft)
    analyticsService?.logEvent(
      review.isOnlyStars ? CampusMapViewEvent.placeRated : .reviewPosted(photoCount: photos.count)
    )
    // Known to be saved, even if the rest can't be loaded again.
    noteChange(toReviewsOf: place.id)
    reviewsByPlaceID[place.id]?.mine.removeAll { $0.id == review.id }
    reviewsByPlaceID[place.id]?.mine.insert(review, at: 0)
    reloadReviews(for: place)
  }

  public func rate(_ place: CampusPlace, stars: Int) async throws {
    guard let existing = reviewsByPlaceID[place.id]?.changeableRating else {
      return try await writeReview(for: place, rating: stars, text: "", photos: [])
    }
    guard stars != existing.rating else { return }
    guard let placeReviewRepository else { throw CocoaError(.featureUnsupported) }
    let changed = try await placeReviewRepository.changeRating(reviewID: existing.id, to: stars)
    analyticsService?.logEvent(CampusMapViewEvent.placeRated)
    noteChange(toReviewsOf: place.id)
    if let index = reviewsByPlaceID[place.id]?.mine.firstIndex(where: { $0.id == changed.id }) {
      reviewsByPlaceID[place.id]?.mine[index] = changed
    }
    reloadReviews(for: place)
  }

  public func deleteReview(_ review: PlaceReview, for place: CampusPlace) async throws {
    guard let placeReviewRepository else { throw CocoaError(.featureUnsupported) }
    try await placeReviewRepository.deleteReview(id: review.id)
    analyticsService?.logEvent(CampusMapViewEvent.reviewDeleted)
    noteChange(toReviewsOf: place.id)
    reviewsByPlaceID[place.id]?.mine.removeAll { $0.id == review.id }
    reviewsByPlaceID[place.id]?.listed.removeAll { $0.id == review.id }
    reloadReviews(for: place)
  }

  /// Uploads the photos that are still files on this device. Returns the server's IDs of them all, in order.
  private func upload(_ photos: [PlacePhoto]) async throws -> [String] {
    guard let placeReviewRepository else { throw CocoaError(.featureUnsupported) }
    for photo in photos {
      guard uploadedPhotoIDs[photo.id] == nil, let url = photo.url, url.isFileURL else { continue }
      uploadedPhotoIDs[photo.id] = try await placeReviewRepository.uploadPhoto(Data(contentsOf: url))
    }
    return photos.map { uploadedPhotoIDs[$0.id] ?? $0.id }
  }
}
