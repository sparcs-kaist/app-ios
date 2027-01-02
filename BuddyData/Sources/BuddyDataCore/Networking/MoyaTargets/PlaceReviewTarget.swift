//
//  PlaceReviewTarget.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation
import Moya
import BuddyDomain

/// Reviews of the places on the campus map.
public enum PlaceReviewTarget: Sendable {
  case summary(placeID: String)
  case reviews(placeID: String, filter: PlaceReviewFilter, sort: PlaceReviewSort, cursor: String?)
  case create(placeID: String, request: PlaceReviewRequestDTO)
  case changeRating(reviewID: String, rating: Int)
  case delete(reviewID: String)
  case setUpvote(reviewID: String, isUpvoted: Bool)
  case report(reviewID: String, reason: String)
  case uploadPhoto(Data)
}

extension PlaceReviewTarget: TargetType, AccessTokenAuthorizable {
  public var baseURL: URL {
    BackendURL.feedBackendURL
  }

  public var path: String {
    switch self {
    case .summary(let placeID):
      "/locations/\(placeID)/reviews/summary"
    case .reviews(let placeID, _, _, _), .create(let placeID, _):
      "/locations/\(placeID)/reviews"
    case .changeRating(let reviewID, _), .delete(let reviewID):
      "/reviews/\(reviewID)"
    case .setUpvote(let reviewID, _):
      "/reviews/\(reviewID)/upvote"
    case .report(let reviewID, _):
      "/reviews/\(reviewID)/report"
    case .uploadPhoto:
      "/images"
    }
  }

  public var method: Moya.Method {
    switch self {
    case .summary, .reviews: .get
    case .create, .uploadPhoto, .report: .post
    case .changeRating: .patch
    case .delete: .delete
    case .setUpvote(_, let isUpvoted): isUpvoted ? .put : .delete
    }
  }

  public var task: Moya.Task {
    switch self {
    case .summary, .delete, .setUpvote:
      return .requestPlain
    case .reviews(_, let filter, let sort, let cursor):
      var parameters = ["sort": sort.rawValue, "limit": "20"]
      switch filter {
      case .written: parameters["written"] = "true"
      case .withPhotos: parameters["has_photos"] = "true"
      case .mine: parameters["mine"] = "true"
      }
      parameters["cursor"] = cursor
      return .requestParameters(parameters: parameters, encoding: URLEncoding.queryString)
    case .create(_, let request):
      return .requestJSONEncodable(request)
    case .changeRating(_, let rating):
      return .requestParameters(parameters: ["rating": rating], encoding: JSONEncoding.default)
    case .report(_, let reason):
      return .requestParameters(parameters: ["reason": reason, "detail": ""], encoding: JSONEncoding.default)
    case .uploadPhoto(let jpeg):
      return .uploadMultipart([
        MultipartFormData(provider: .data(jpeg), name: "file", fileName: "photo.jpg", mimeType: "image/jpeg")
      ])
    }
  }

  public var headers: [String: String]? {
    [
      "Origin": "sparcsapp",
      "Content-Type": "application/json"
    ]
  }

  public var authorizationType: Moya.AuthorizationType? {
    .bearer
  }
}
