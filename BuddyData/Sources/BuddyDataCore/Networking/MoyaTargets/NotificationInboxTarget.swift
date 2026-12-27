//
//  NotificationInboxTarget.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import Moya

/// The Feed and Ara notification list Buddy's backend keeps.
public enum NotificationInboxTarget {
  case notifications(cursor: String?, limit: Int)
  case unreadCount
  case markRead(id: String)
  case markAllRead
}

extension NotificationInboxTarget: TargetType, AccessTokenAuthorizable {
  public var baseURL: URL {
    BackendURL.feedBackendURL
  }

  public var path: String {
    switch self {
    case .notifications:
      "/notifications"
    case .unreadCount:
      "/notifications/unread_count"
    case .markRead(let id):
      "/notifications/\(id)/read"
    case .markAllRead:
      "/notifications/read_all"
    }
  }

  public var method: Moya.Method {
    switch self {
    case .notifications, .unreadCount:
      .get
    case .markRead, .markAllRead:
      .post
    }
  }

  public var task: Moya.Task {
    switch self {
    case .notifications(let cursor, let limit):
      var parameters: [String: Any] = ["limit": limit]
      if let cursor { parameters["cursor"] = cursor }
      return .requestParameters(parameters: parameters, encoding: URLEncoding.queryString)
    case .unreadCount, .markRead, .markAllRead:
      return .requestPlain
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
