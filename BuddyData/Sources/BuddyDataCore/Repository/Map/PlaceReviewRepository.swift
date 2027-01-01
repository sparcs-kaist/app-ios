//
//  PlaceReviewRepository.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation
import BuddyDomain

@preconcurrency
import Moya

public final class PlaceReviewRepository: PlaceReviewRepositoryProtocol {
  private let provider: MoyaProvider<PlaceReviewTarget>

  public init(provider: MoyaProvider<PlaceReviewTarget>) {
    self.provider = provider
  }

  public func fetchSummary(placeID: String) async throws -> PlaceRatingSummary? {
    let summary = try await provider.request(.summary(placeID: placeID)).map(PlaceReviewSummaryDTO.self)
    return PlaceRatingSummary(average: summary.average, distribution: summary.distribution)
  }

  public func fetchReviews(
    placeID: String,
    filter: PlaceReviewFilter,
    sort: PlaceReviewSort,
    cursor: String?
  ) async throws -> PlaceReviewPage {
    let page = try await provider
      .request(.reviews(placeID: placeID, filter: filter, sort: sort, cursor: cursor))
      .map(PlaceReviewPageDTO.self)
    return PlaceReviewPage(reviews: page.items.map { $0.toModel() }, nextCursor: page.nextCursor)
  }

  public func createReview(placeID: String, draft: PlaceReviewDraft) async throws -> PlaceReview {
    try await write(.create(placeID: placeID, request: PlaceReviewRequestDTO(draft)))
  }

  public func changeRating(reviewID: String, to rating: Int) async throws -> PlaceReview {
    try await write(.changeRating(reviewID: reviewID, rating: rating))
  }

  public func deleteReview(id: String) async throws {
    _ = try await provider.request(.delete(reviewID: id))
  }

  public func setUpvote(reviewID: String, isUpvoted: Bool) async throws -> Int {
    try await provider
      .request(.setUpvote(reviewID: reviewID, isUpvoted: isUpvoted))
      .map(PlaceReviewUpvoteDTO.self)
      .upvotes
  }

  public func reportReview(id: String, reason: FeedReportType) async throws {
    _ = try await provider.request(.report(reviewID: id, reason: reason.rawValue))
  }

  public func uploadPhoto(_ jpeg: Data) async throws -> String {
    try await provider.request(.uploadPhoto(jpeg)).map(UploadedPhotoDTO.self).id
  }

  /// Turns the server's refusals into `PlaceReviewError`s the user can act on.
  private func write(_ target: PlaceReviewTarget) async throws -> PlaceReview {
    let response = try await provider.requestAllowingFailure(target)
    switch response.statusCode {
    case 200...299:
      return try response.map(PlaceReviewDTO.self).toModel()
    case 404:
      throw NetworkError.notFound
    case 409:
      throw PlaceReviewError.limitReached
    case 429:
      let retryAfter = response.response?.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
      throw PlaceReviewError.tooSoon(retryAfter: retryAfter)
    default:
      throw NetworkError.serverError(statusCode: response.statusCode)
    }
  }
}
