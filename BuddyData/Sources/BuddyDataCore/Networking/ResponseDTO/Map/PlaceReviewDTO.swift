//
//  PlaceReviewDTO.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "PlaceReview")

struct PlaceReviewDTO: Decodable {
  let id: String
  let placeID: String
  let rating: Int
  let content: String
  let authorName: String
  let createdAt: String
  let upvotes: Int
  let isUpvoted: Bool
  let isAuthor: Bool
  let images: [FeedImageDTO]

  enum CodingKeys: String, CodingKey {
    case id, rating, content, upvotes, images
    case placeID = "location_id"
    case authorName = "author_name"
    case createdAt = "created_at"
    case isUpvoted = "is_upvoted"
    case isAuthor = "is_author"
  }

  func toModel() -> PlaceReview {
    let date = createdAt.toDate()
    if date == nil { logger.error("Unreadable date of a review: \(createdAt, privacy: .public)") }
    return PlaceReview(
      id: id,
      placeID: placeID,
      authorName: authorName,
      rating: rating,
      text: content,
      createdAt: date,
      photos: images.compactMap { $0.toModel() }.map { PlacePhoto(id: $0.id, url: $0.url) },
      upvotes: upvotes,
      isUpvoted: isUpvoted,
      isMine: isAuthor
    )
  }
}

struct PlaceReviewPageDTO: Decodable {
  let items: [PlaceReviewDTO]
  let nextCursor: String?

  enum CodingKeys: String, CodingKey {
    case items
    case nextCursor = "next_cursor"
  }
}

struct PlaceReviewSummaryDTO: Decodable {
  let average: Double?
  let distribution: [Int]
}

struct PlaceReviewUpvoteDTO: Decodable {
  let upvotes: Int
}

struct UploadedPhotoDTO: Decodable {
  let id: String
}

public struct PlaceReviewRequestDTO: Encodable, Sendable {
  let rating: Int
  let content: String
  let imageIDs: [String]

  enum CodingKeys: String, CodingKey {
    case rating, content
    case imageIDs = "image_ids"
  }

  init(_ draft: PlaceReviewDraft) {
    rating = draft.rating
    content = draft.text
    imageIDs = draft.photoIDs
  }
}
