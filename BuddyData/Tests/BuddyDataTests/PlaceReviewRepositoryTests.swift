import Foundation
import Moya
import os
import Testing
import BuddyDomain
@testable import BuddyDataCore

@Suite("Place reviews")
struct PlaceReviewRepositoryTests {
  private static let review = """
    {"id":"r1","location_id":"p1","rating":4,"content":"Good noodles","author_name":"넙죽이","profile_image_url":null,
     "created_at":"2026-12-31T08:29:27.542Z","edited_at":null,"upvotes":3,"is_upvoted":true,"is_author":true,
     "images":[{"id":"i1","url":"https://cdn.test/i1.jpg","mime_type":"image/jpeg","size_bytes":10,"spoiler":false}]}
    """

  // MARK: - Reading

  @Test func readsAPageOfReviews() async throws {
    let stub = ReviewAPIStub(200, #"{"items":[\#(Self.review)],"next_cursor":"next","has_next":true}"#)

    let page = try await stub.repository.fetchReviews(placeID: "p1", filter: .written, sort: .critical, cursor: "here")

    let review = try #require(page.reviews.first)
    #expect(review.id == "r1")
    #expect(review.placeID == "p1")
    #expect(review.authorName == "넙죽이")
    #expect(review.rating == 4)
    #expect(review.text == "Good noodles")
    #expect(abs(try #require(review.createdAt).timeIntervalSince1970 - 1_798_705_767.542) < 0.01)
    #expect(review.photos == [PlacePhoto(id: "i1", url: URL(string: "https://cdn.test/i1.jpg"))])
    #expect(review.upvotes == 3)
    #expect(review.isUpvoted)
    #expect(review.isMine)
    #expect(page.nextCursor == "next")

    let request = try #require(stub.requests.first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/v1/locations/p1/reviews")
    #expect(query(of: request) == ["sort": "critical", "limit": "20", "written": "true", "cursor": "here"])
  }

  @Test func aDateThatCantBeReadIsntToday() async throws {
    let review = Self.review.replacingOccurrences(of: "2026-12-31T08:29:27.542Z", with: "yesterday")
    let stub = ReviewAPIStub(200, #"{"items":[\#(review)],"next_cursor":null,"has_next":false}"#)

    let page = try await stub.repository.fetchReviews(placeID: "p1", filter: .written, sort: .recent, cursor: nil)

    #expect(page.reviews.map(\.id) == ["r1"])
    #expect(page.reviews.first?.createdAt == nil)
  }

  @Test(arguments: [(PlaceReviewFilter.mine, "mine"), (.withPhotos, "has_photos")])
  func asksForSomeOfTheReviews(filter: PlaceReviewFilter, name: String) async throws {
    let stub = ReviewAPIStub(200, #"{"items":[],"next_cursor":null,"has_next":false}"#)

    let page = try await stub.repository.fetchReviews(placeID: "p1", filter: filter, sort: .recent, cursor: nil)

    #expect(page.reviews.isEmpty)
    #expect(page.nextCursor == nil)
    #expect(try query(of: #require(stub.requests.first)) == ["sort": "recent", "limit": "20", name: "true"])
  }

  @Test func readsTheSummary() async throws {
    let stub = ReviewAPIStub(200, #"{"average":3.5,"count":4,"written_count":2,"distribution":[1,0,0,2,1]}"#)

    let summary = try #require(try await stub.repository.fetchSummary(placeID: "p1"))

    #expect(summary.average == 3.5)
    #expect(summary.count == 4)
    #expect(summary.distribution == [1, 0, 0, 2, 1])
    #expect(summary.positiveShare == 0.75)
    #expect(stub.requests.first?.url?.path == "/v1/locations/p1/reviews/summary")
  }

  /// So that they show before the reviews are here.
  @Test func startsFromTheRatingsListedWithThePlace() throws {
    func reviews(_ distribution: [Int]?) -> PlaceReviews {
      PlaceReviews(of: CampusPlace(
        id: "p1", name: "P", nameKo: "P", category: .cafe, latitude: 0, longitude: 0, ratingDistribution: distribution
      ).adding(CampusPlaceDetails()))
    }

    let rated = reviews([1, 0, 0, 2, 1])
    #expect(rated.summary?.average == 3.5)
    #expect(rated.summary?.count == 4)
    #expect(rated.isSummaryKnown)
    #expect(rated.phase == .loading)

    let unrated = reviews([0, 0, 0, 0, 0])
    #expect(unrated.summary == nil)
    #expect(unrated.isSummaryKnown)

    #expect(!reviews(nil).isSummaryKnown)
  }

  @Test func hasNoSummaryWithoutRatings() async throws {
    let stub = ReviewAPIStub(200, #"{"average":null,"count":0,"written_count":0,"distribution":[0,0,0,0,0]}"#)

    #expect(try await stub.repository.fetchSummary(placeID: "p1") == nil)
  }

  @Test func letsTheUserWriteUpToTheLimit() {
    func review(_ id: String) -> PlaceReview {
      PlaceReview(id: id, placeID: "p1", authorName: "A", rating: 3, text: "", createdAt: .now, isMine: true)
    }
    var reviews = PlaceReviews()
    #expect(reviews.canWriteAnother)
    reviews.mine = [review("a")]
    #expect(reviews.canWriteAnother)
    reviews.mine.append(review("b"))
    #expect(!reviews.canWriteAnother)
  }

  @Test func onlyABareRatingCanBeChanged() {
    func review(_ id: String, text: String = "", photos: [PlacePhoto] = []) -> PlaceReview {
      PlaceReview(id: id, placeID: "p1", authorName: "A", rating: 3, text: text, createdAt: .now, photos: photos, isMine: true)
    }
    var reviews = PlaceReviews()
    #expect(reviews.changeableRating == nil)
    reviews.mine = [review("words", text: "Hi"), review("photo", photos: [PlacePhoto(id: "i1")])]
    #expect(reviews.changeableRating == nil)
    reviews.mine = [review("words", text: "Hi"), review("stars")]
    #expect(reviews.changeableRating?.id == "stars")
  }

  // MARK: - Writing

  @Test func sendsANewReview() async throws {
    let stub = ReviewAPIStub(201, Self.review)
    let draft = PlaceReviewDraft(rating: 4, text: "Good noodles", photoIDs: ["i2", "i1"])

    #expect(try await stub.repository.createReview(placeID: "p1", draft: draft).id == "r1")

    #expect(stub.requests.map(\.httpMethod) == ["POST"])
    #expect(stub.requests.map { $0.url?.path } == ["/v1/locations/p1/reviews"])
    for request in stub.requests {
      let body = try JSONSerialization.jsonObject(with: #require(request.httpBody)) as? NSDictionary
      #expect(body == ["rating": 4, "content": "Good noodles", "image_ids": ["i2", "i1"]])
    }
  }

  @Test func changesOnlyTheStars() async throws {
    let stub = ReviewAPIStub(200, Self.review)

    #expect(try await stub.repository.changeRating(reviewID: "r1", to: 2).id == "r1")

    let request = try #require(stub.requests.first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/v1/reviews/r1")
    let body = try JSONSerialization.jsonObject(with: #require(request.httpBody)) as? NSDictionary
    #expect(body == ["rating": 2])
  }

  @Test func saysWhyAReviewWasRefused() async throws {
    let draft = PlaceReviewDraft(rating: 5, text: "", photoIDs: [])

    await #expect(throws: PlaceReviewError.limitReached) {
      try await ReviewAPIStub(409, "{}").repository.createReview(placeID: "p1", draft: draft)
    }
    await #expect(throws: PlaceReviewError.tooSoon(retryAfter: 90)) {
      try await ReviewAPIStub(429, "{}", headers: ["Retry-After": "90"]).repository.createReview(placeID: "p1", draft: draft)
    }
    await #expect(throws: PlaceReviewError.tooSoon(retryAfter: nil)) {
      try await ReviewAPIStub(429, "{}").repository.createReview(placeID: "p1", draft: draft)
    }
    await #expect(throws: NetworkError.self) {
      try await ReviewAPIStub(500, "{}").repository.createReview(placeID: "p1", draft: draft)
    }
  }

  @Test func upvotesAndTakesItBack() async throws {
    let stub = ReviewAPIStub(200, #"{"upvotes":7,"is_upvoted":true}"#)

    #expect(try await stub.repository.setUpvote(reviewID: "r1", isUpvoted: true) == 7)
    _ = try await stub.repository.setUpvote(reviewID: "r1", isUpvoted: false)

    #expect(stub.requests.map(\.httpMethod) == ["PUT", "DELETE"])
    #expect(stub.requests.allSatisfy { $0.url?.path == "/v1/reviews/r1/upvote" })
  }

  @Test func reportsAReview() async throws {
    let stub = ReviewAPIStub(202, #"{"message":"Report submitted successfully"}"#)

    try await stub.repository.reportReview(id: "r1", reason: .commercialAd)

    let request = try #require(stub.requests.first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/v1/reviews/r1/report")
    let body = try JSONSerialization.jsonObject(with: #require(request.httpBody)) as? NSDictionary
    #expect(body == ["reason": "COMMERCIAL_AD", "detail": ""])
  }

  @Test func deletesAReview() async throws {
    let stub = ReviewAPIStub(204, "")

    try await stub.repository.deleteReview(id: "r1")

    #expect(stub.requests.first?.httpMethod == "DELETE")
    #expect(stub.requests.first?.url?.path == "/v1/reviews/r1")
  }

  @Test func readsTheIDOfAnUploadedPhoto() async throws {
    let stub = ReviewAPIStub(201, #"{"id":"i9","url":"https://cdn.test/i9.jpg","mime_type":"image/jpeg","size_bytes":3}"#)

    #expect(try await stub.repository.uploadPhoto(Data("jpg".utf8)) == "i9")
  }

  private func query(of request: URLRequest) -> [String: String] {
    let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  }
}

/// Answers every request alike, and keeps the requests.
private final class ReviewAPIStub: Sendable {
  let repository: PlaceReviewRepository
  private let sent: OSAllocatedUnfairLock<[URLRequest]>

  var requests: [URLRequest] { sent.withLock { $0 } }

  init(_ status: Int, _ body: String, headers: [String: String] = [:]) {
    let sent = OSAllocatedUnfairLock<[URLRequest]>(initialState: [])
    self.sent = sent
    repository = PlaceReviewRepository(provider: MoyaProvider<PlaceReviewTarget>(
      endpointClosure: { target in
        let endpoint = MoyaProvider<PlaceReviewTarget>.defaultEndpointMapping(for: target)
        if let request = try? endpoint.urlRequest() { sent.withLock { $0.append(request) } }
        let response = HTTPURLResponse(url: target.baseURL, statusCode: status, httpVersion: nil, headerFields: headers)!
        return Endpoint(
          url: endpoint.url,
          sampleResponseClosure: { .response(response, Data(body.utf8)) },
          method: endpoint.method,
          task: endpoint.task,
          httpHeaderFields: endpoint.httpHeaderFields
        )
      },
      stubClosure: MoyaProvider.immediatelyStub
    ))
  }
}
