//
//  OTLReviewTarget.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 07/03/2026.
//

import Foundation
import Moya

public enum OTLReviewTarget {
  case fetchReviews(courseID: Int, professorID: Int?, offset: Int, limit: Int)
  /// The signed-in user's own reviews, of every lecture.
  case fetchWrittenReviews
  case writeReview(lectureID: Int, content: String, grade: Int, load: Int, speech: Int)
  case updateReview(reviewID: Int, content: String, grade: Int, load: Int, speech: Int)
  case likeReview(reviewID: Int)
  case unlikeReview(reviewID: Int)
}

extension OTLReviewTarget: TargetType, AccessTokenAuthorizable {
  public var baseURL: URL {
    BackendURL.otlBackendURL
  }

  public var path: String {
    switch self {
    case .fetchReviews, .writeReview:
      "/api/v2/reviews"
    case .fetchWrittenReviews:
      "/api/v2/users/written-reviews"
    case .updateReview(let reviewID, _, _, _, _):
      "/api/v2/reviews/\(reviewID)"
    case .likeReview(let reviewID), .unlikeReview(let reviewID):
      "/api/v2/reviews/\(reviewID)/liked"
    }
  }

  public var method: Moya.Method {
    switch self {
    case .fetchReviews, .fetchWrittenReviews:
        .get
    case .writeReview:
        .post
    case .updateReview:
        .put
    case .likeReview, .unlikeReview:
        .patch
    }
  }

  public var task: Moya.Task {
    switch self {
    case .fetchReviews(let courseID, let professorID, let offset, let limit):
      var parameters: [String: Any] = [
        "mode": "default",
        "courseId": courseID,
        "offset": offset,
        "limit": limit
      ]
      if let professorID {
        parameters["professorId"] = professorID
      }
      return .requestParameters(parameters: parameters, encoding: URLEncoding.default)
    case .writeReview(let lectureID, let content, let grade, let load, let speech):
        return .requestParameters(parameters: [
          "lectureId": lectureID,
          "content": content,
          "grade": grade,
          "load": load,
          "speech": speech
        ], encoding: JSONEncoding.default)
    case .fetchWrittenReviews:
      return .requestPlain
    case .updateReview(_, let content, let grade, let load, let speech):
      return .requestParameters(parameters: [
        "content": content,
        "grade": grade,
        "load": load,
        "speech": speech
      ], encoding: JSONEncoding.default)
    case .likeReview(let reviewID):
      return .requestParameters(parameters: [
        "action": "like",
        "reviewId": reviewID
      ], encoding: JSONEncoding.default)
    case .unlikeReview(let reviewID):
      return .requestParameters(parameters: [
        "action": "unlike",
        "reviewId": reviewID
      ], encoding: JSONEncoding.default)
    }
  }

  public var headers: [String: String]? {
    var headers = [
      "Content-Type": "application/json",
      "Accept-Language": Bundle.main.preferredLocalizations.first ?? "ko"
    ]
    
    #if DEBUG
    if !OTLDebugSecrets.key.isEmpty {
      headers["X-SID-AUTH-TOKEN"] = OTLDebugSecrets.key
    }
    #endif
    
    return headers
  }

  public var authorizationType: Moya.AuthorizationType? {
    .bearer
  }
}
