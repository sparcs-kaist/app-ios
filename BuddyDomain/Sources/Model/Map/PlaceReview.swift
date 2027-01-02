//
//  PlaceReview.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 14/11/2026.
//

import Foundation

/// What someone wrote about a place: a star rating, a few words and, sometimes, photos.
///
/// A place has no photos of its own. The ones its card shows are gathered from its reviews.
public struct PlaceReview: Identifiable, Hashable, Sendable {
  public let id: String
  public let placeID: String
  public let authorName: String
  /// Whole stars, 1...5.
  public let rating: Int
  public let text: String
  /// Nil when the server's date couldn't be read.
  public let createdAt: Date?
  public let photos: [PlacePhoto]
  public var upvotes: Int
  /// Whether the signed-in user has upvoted it.
  public var isUpvoted: Bool
  /// Whether the signed-in user wrote it.
  public let isMine: Bool

  public init(
    id: String,
    placeID: String,
    authorName: String,
    rating: Int,
    text: String,
    createdAt: Date?,
    photos: [PlacePhoto] = [],
    upvotes: Int = 0,
    isUpvoted: Bool = false,
    isMine: Bool = false
  ) {
    self.id = id
    self.placeID = placeID
    self.authorName = authorName
    self.rating = rating
    self.text = text
    self.createdAt = createdAt
    self.photos = photos
    self.upvotes = upvotes
    self.isUpvoted = isUpvoted
    self.isMine = isMine
  }

  /// Whether it is a rating without a word or a photo. Only the stars of such a one can be changed.
  public var isOnlyStars: Bool {
    text.isEmpty && photos.isEmpty
  }
}

/// A photo attached to a review. Mock photos carry no URL; the UI draws a placeholder tinted by `hue`.
/// A photo the user has just attached points at a file on the device until it is uploaded.
public struct PlacePhoto: Identifiable, Hashable, Sendable {
  public let id: String
  public let url: URL?
  public let caption: String?
  /// 0...1, used to vary the placeholders of mock photos.
  public let hue: Double

  public init(id: String, url: URL? = nil, caption: String? = nil, hue: Double = 0) {
    self.id = id
    self.url = url
    self.caption = caption
    self.hue = hue
  }
}

/// A place's ratings added up: the average, and how many gave each number of stars.
public struct PlaceRatingSummary: Hashable, Sendable {
  public let average: Double
  public let count: Int
  /// Ratings per star, index 0 for one star through index 4 for five.
  public let distribution: [Int]

  /// Nil when there is nothing to average.
  public init?(average: Double?, distribution: [Int]) {
    let count = distribution.reduce(0, +)
    guard let average, count > 0, distribution.count == 5 else { return nil }
    self.average = average
    self.count = count
    self.distribution = distribution
  }

  /// For ratings that come without their average.
  public init?(distribution: [Int]) {
    let count = distribution.reduce(0, +)
    let stars = distribution.enumerated().reduce(0) { $0 + ($1.offset + 1) * $1.element }
    self.init(average: count > 0 ? Double(stars) / Double(count) : nil, distribution: distribution)
  }

  /// How many of the ratings are four or five stars, 0...1.
  public var positiveShare: Double {
    Double(distribution[3] + distribution[4]) / Double(count)
  }
}

/// The order a place's reviews are listed in, named as the server names them. Ties go to the more
/// upvoted review, then the newer one.
public enum PlaceReviewSort: String, CaseIterable, Sendable {
  case helpful
  case favorable
  case critical
  case recent
}

/// Which of a place's reviews to list.
public enum PlaceReviewFilter: Sendable {
  /// Those with something to read or look at.
  case written
  case withPhotos
  /// The signed-in user's own, bare star ratings included.
  case mine
}

public struct PlaceReviewPage: Sendable {
  public let reviews: [PlaceReview]
  /// Where the next page starts; nil on the last one.
  public let nextCursor: String?

  public init(reviews: [PlaceReview], nextCursor: String?) {
    self.reviews = reviews
    self.nextCursor = nextCursor
  }
}

/// A review as sent to the server. The photos are uploaded first and go by their IDs, in order.
public struct PlaceReviewDraft: Sendable, Equatable {
  /// As many characters, counted as Unicode scalars, as the server takes.
  public static let textLimit = 280

  public let rating: Int
  public let text: String
  public let photoIDs: [String]

  public init(rating: Int, text: String, photoIDs: [String]) {
    self.rating = rating
    self.text = text
    self.photoIDs = photoIDs
  }
}

/// What is known of a place's reviews so far.
public struct PlaceReviews: Sendable {
  public enum Phase: Sendable {
    case loading
    case loaded
    case failed
  }

  /// As many reviews as one user can leave for one place.
  public static let limitPerUser = 2

  public var phase: Phase = .loading
  public var summary: PlaceRatingSummary?
  /// Whether `summary` is known, in which case nil means that nobody has rated the place.
  public var isSummaryKnown = false
  /// The user's own, newest first.
  public var mine: [PlaceReview] = []
  /// Whether `mine` is known. It stays so when loading again fails, as it is all there is to rate by.
  public var isMineKnown = false
  /// Written reviews in the order of `sort`, as many pages as were asked for.
  public var listed: [PlaceReview] = []
  /// Photos from the newest reviews that have any.
  public var photos: [PlacePhoto] = []
  public var sort: PlaceReviewSort = .recent
  public var nextCursor: String?
  /// Whether the page at `nextCursor` couldn't be loaded, and waits for the user to ask again.
  public var hasNextPageFailed = false

  /// The rating the user left without a word, which they can still change.
  public var changeableRating: PlaceReview? {
    mine.first(where: \.isOnlyStars)
  }

  /// Whether the user has a review left to write here.
  public var canWriteAnother: Bool {
    mine.count < Self.limitPerUser
  }

  public init() {}

  /// What the list of places already tells, until the rest is here.
  public init(of place: CampusPlace) {
    guard let distribution = place.ratingDistribution else { return }
    summary = PlaceRatingSummary(distribution: distribution)
    isSummaryKnown = true
  }
}
