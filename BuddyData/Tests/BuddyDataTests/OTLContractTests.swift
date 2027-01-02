import Testing
import Foundation
import Moya
import BuddyDomain
@testable import BuddyDataCore

/// Request and response shapes that must match what otlplus-server and the web send.
@Suite("OTL contract")
struct OTLContractTests {
  @Test func writingAReviewSendsLectureID() throws {
    let target = OTLReviewTarget.writeReview(lectureID: 11, content: "Good", grade: 5, load: 4, speech: 3)
    let request = try MoyaProvider<OTLReviewTarget>.defaultEndpointMapping(for: target).urlRequest()
    let body = try #require(request.httpBody)
    let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])

    #expect(request.url?.path == "/api/v2/reviews")
    #expect(request.httpMethod == "POST")
    #expect(json["lectureId"] as? Int == 11)
    #expect(json["lecture"] == nil)
  }

  @Test func editingAReviewPutsToTheReview() throws {
    let target = OTLReviewTarget.updateReview(reviewID: 7, content: "Better", grade: 5, load: 4, speech: 3)
    let request = try MoyaProvider<OTLReviewTarget>.defaultEndpointMapping(for: target).urlRequest()
    let body = try #require(request.httpBody)
    let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])

    #expect(request.url?.path == "/api/v2/reviews/7")
    #expect(request.httpMethod == "PUT")
    #expect(json["content"] as? String == "Better")
    #expect(json["grade"] as? Int == 5)
    #expect(json["load"] as? Int == 4)
    #expect(json["speech"] as? Int == 3)
  }

  @Test func writtenReviewsDecode() throws {
    let request = try MoyaProvider<OTLReviewTarget>.defaultEndpointMapping(for: .fetchWrittenReviews).urlRequest()
    #expect(request.url?.path == "/api/v2/users/written-reviews")
    #expect(request.httpMethod == "GET")

    let json = #"""
    {"reviews":[{"id":7,"courseId":1,"lectureId":11,"courseName":"Calculus I","professors":[{"id":3,"name":"Kim"}],
    "year":2026,"semester":3,"content":"Good","like":2,"grade":5,"load":4,"speech":3,"isDeleted":false,"likedByUser":false}]}
    """#
    let reviews = try JSONDecoder().decode(WrittenReviewsDTO.self, from: Data(json.utf8)).reviews.map { $0.toModel() }
    #expect(reviews.map(\.id) == [7])
    #expect(reviews.first?.lectureID == 11)
    #expect(reviews.first?.grade == "A")
  }

  @Test func friendsDecodeBetweenSemesters() throws {
    // `hasScheduleNow` is null while no semester is running.
    let json = #"{"id":1,"name":"Sujin Park","isFavorite":true,"hasScheduleNow":null}"#
    let friend = try JSONDecoder().decode(FriendDTO.self, from: Data(json.utf8)).toModel()
    #expect(friend.hasScheduleNow == nil)
  }
}
