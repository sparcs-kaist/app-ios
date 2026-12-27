//
//  NotificationsViewEvent.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import BuddyDomain
import Foundation

enum NotificationsViewEvent: Event {
  case notificationOpened(InboxNotification.Kind)
  case markedAllRead

  var source: String { "NotificationsView" }

  var name: String {
    switch self {
    case .notificationOpened:
      "notification_opened"
    case .markedAllRead:
      "notifications_marked_all_read"
    }
  }

  var parameters: [String: Any] {
    switch self {
    case .notificationOpened(let kind):
      ["source": source, "kind": kind.analyticsName]
    case .markedAllRead:
      ["source": source]
    }
  }
}

private extension InboxNotification.Kind {
  var analyticsName: String {
    switch self {
    case .feedComment: "feed_comment"
    case .feedReply: "feed_reply"
    case .araComment: "ara_comment"
    case .araReply: "ara_reply"
    case .other: "other"
    }
  }
}
