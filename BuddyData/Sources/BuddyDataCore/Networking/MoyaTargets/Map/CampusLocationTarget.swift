//
//  CampusLocationTarget.swift
//  BuddyDataCore
//
//  Created by 하정우 on 11/29/26.
//

import Foundation
import Moya

/// The Campus map's places, served by sparcsapp-back under `/v1/locations`.
public enum CampusLocationTarget {
  case fetchLocations
  case fetchLocation(id: String)
}

extension CampusLocationTarget: TargetType, AccessTokenAuthorizable {
  public var baseURL: URL {
    return BackendURL.feedBackendURL
  }
  public var path: String {
    switch self {
    case .fetchLocations: "/locations"
    case .fetchLocation(let id): "/locations/\(id)"
    }
  }
  public var method: Moya.Method { .get }
  public var task: Moya.Task { .requestPlain }
  public var headers: [String: String]? { ["Content-Type": "application/json"] }
  public var authorizationType: Moya.AuthorizationType? { .bearer }
}
