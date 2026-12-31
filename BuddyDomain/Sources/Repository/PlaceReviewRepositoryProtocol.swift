//
//  PlaceReviewRepositoryProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation

public protocol PlaceReviewRepositoryProtocol: Sendable {
  /// Nil for a place no one has rated.
  func fetchSummary(placeID: String) async throws -> PlaceRatingSummary?
  func fetchReviews(
    placeID: String,
    filter: PlaceReviewFilter,
    sort: PlaceReviewSort,
    cursor: String?
  ) async throws -> PlaceReviewPage
  /// Throws a `PlaceReviewError` when the user may not leave another.
  func createReview(placeID: String, draft: PlaceReviewDraft) async throws -> PlaceReview
  func updateReview(id: String, draft: PlaceReviewDraft) async throws -> PlaceReview
  func deleteReview(id: String) async throws
  /// Adds or takes back the user's upvote. Returns how many there are now.
  func setUpvote(reviewID: String, isUpvoted: Bool) async throws -> Int
  /// Uploads a JPEG to attach to a review. Returns the ID it goes by.
  func uploadPhoto(_ jpeg: Data) async throws -> String
}
