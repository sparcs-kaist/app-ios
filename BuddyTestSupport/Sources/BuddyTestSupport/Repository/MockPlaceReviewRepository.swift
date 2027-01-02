//
//  MockPlaceReviewRepository.swift
//  BuddyTestSupport
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import os
import BuddyDomain

/// Behaves as the server does: what is written, changed or deleted is in what is read afterwards.
public final class MockPlaceReviewRepository: PlaceReviewRepositoryProtocol, Sendable {
  private struct State {
    var reviews: [PlaceReview]
    var pageSize = 20
    var error: (any Error)?
    /// Called with the order of each list of written reviews, once its answer is settled.
    var onFetchWritten: @Sendable (PlaceReviewSort) async -> Void = { _ in }
    var onUpvote: @Sendable () async -> Void = {}
  }

  private let state: OSAllocatedUnfairLock<State>

  public init(_ reviews: [PlaceReview] = []) {
    state = OSAllocatedUnfairLock(initialState: State(reviews: reviews))
  }

  /// Every request fails with this, until it is nil again.
  public var error: (any Error)? {
    get { state.withLock { $0.error } }
    set { state.withLock { $0.error = newValue } }
  }

  public var pageSize: Int {
    get { state.withLock { $0.pageSize } }
    set { state.withLock { $0.pageSize = newValue } }
  }

  public func onFetchWritten(_ action: @escaping @Sendable (PlaceReviewSort) async -> Void) {
    state.withLock { $0.onFetchWritten = action }
  }

  public func onUpvote(_ action: @escaping @Sendable () async -> Void) {
    state.withLock { $0.onUpvote = action }
  }

  private func read<T: Sendable>(_ body: @Sendable (inout State) -> T) throws -> T {
    try state.withLock { state in
      if let error = state.error { throw error }
      return body(&state)
    }
  }

  public func fetchSummary(placeID: String) async throws -> PlaceRatingSummary? {
    try read { state in
      PlaceRatingSummary(distribution: (1...5).map { stars in state.reviews.count { $0.rating == stars } })
    }
  }

  public func fetchReviews(
    placeID: String, filter: PlaceReviewFilter, sort: PlaceReviewSort, cursor: String?
  ) async throws -> PlaceReviewPage {
    let page = try read { state in
      var reviews = state.reviews.filter { review in
        switch filter {
        case .written: !review.isOnlyStars
        case .withPhotos: !review.photos.isEmpty
        case .mine: review.isMine
        }
      }
      if sort == .favorable { reviews.sort { $0.rating > $1.rating } }
      if sort == .critical { reviews.sort { $0.rating < $1.rating } }
      let start = cursor.flatMap(Int.init) ?? 0, end = start + state.pageSize
      return PlaceReviewPage(
        reviews: Array(reviews.dropFirst(start).prefix(state.pageSize)),
        nextCursor: end < reviews.count ? String(end) : nil
      )
    }
    if filter == .written { await state.withLock { $0.onFetchWritten }(sort) }
    return page
  }

  public func createReview(placeID: String, draft: PlaceReviewDraft) async throws -> PlaceReview {
    try read { state in
      let review = PlaceReview(
        id: "new-\(state.reviews.count)", placeID: placeID, authorName: "Me", rating: draft.rating, text: draft.text,
        createdAt: .now, isMine: true
      )
      state.reviews.insert(review, at: 0)
      return review
    }
  }

  public func changeRating(reviewID: String, to rating: Int) async throws -> PlaceReview {
    let changed = try read { state -> PlaceReview? in
      guard let index = state.reviews.firstIndex(where: { $0.id == reviewID }) else { return nil }
      let old = state.reviews[index]
      state.reviews[index] = PlaceReview(
        id: old.id, placeID: old.placeID, authorName: old.authorName, rating: rating, text: old.text,
        createdAt: old.createdAt, isMine: old.isMine
      )
      return state.reviews[index]
    }
    guard let changed else { throw TestError.notConfigured }
    return changed
  }

  public func deleteReview(id: String) async throws {
    try read { $0.reviews.removeAll { $0.id == id } }
  }

  public func setUpvote(reviewID: String, isUpvoted: Bool) async throws -> Int {
    await state.withLock { $0.onUpvote }()
    return try read { state in
      guard let index = state.reviews.firstIndex(where: { $0.id == reviewID }) else { return 0 }
      state.reviews[index].isUpvoted = isUpvoted
      state.reviews[index].upvotes += isUpvoted ? 1 : -1
      return state.reviews[index].upvotes
    }
  }

  public func reportReview(id: String, reason: FeedReportType) async throws { try read { _ in } }
  public func uploadPhoto(_ jpeg: Data) async throws -> String { try read { _ in "photo" } }
}
