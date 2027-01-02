//
//  OTLReviewRepositoryProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 07/03/2026.
//

import Foundation

public protocol OTLReviewRepositoryProtocol: Sendable {
  func fetchReviews(courseID: Int, professorID: Int?, offset: Int, limit: Int) async throws -> LectureReviewPage
  /// The signed-in user's own reviews, of every lecture.
  func fetchWrittenReviews() async throws -> [LectureReview]
  func writeReview(lectureID: Int, content: String, grade: Int, load: Int, speech: Int) async throws
  func updateReview(reviewID: Int, content: String, grade: Int, load: Int, speech: Int) async throws
  func likeReview(reviewID: Int) async throws
  func unlikeReview(reviewID: Int) async throws
}
