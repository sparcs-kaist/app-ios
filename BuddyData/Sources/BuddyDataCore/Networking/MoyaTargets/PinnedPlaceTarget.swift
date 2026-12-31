//
//  PinnedPlaceTarget.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation
import Moya

/// The places the user pinned on the map. The list is always read and written whole.
public enum PinnedPlaceTarget: Sendable {
  case fetch
  case replace(placeIDs: [String])
}

extension PinnedPlaceTarget: TargetType, AccessTokenAuthorizable {
  public var baseURL: URL {
    BackendURL.feedBackendURL
  }

  public var path: String {
    "/me/pinned-places"
  }

  public var method: Moya.Method {
    switch self {
    case .fetch: .get
    case .replace: .put
    }
  }

  public var task: Moya.Task {
    switch self {
    case .fetch:
      .requestPlain
    case .replace(let placeIDs):
      .requestJSONEncodable(["place_ids": placeIDs])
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
