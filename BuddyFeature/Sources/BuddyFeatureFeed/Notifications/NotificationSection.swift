//
//  NotificationSection.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import BuddyDomain

/// When notifications arrived, for the headings that split the list.
enum NotificationSection: Hashable, CaseIterable {
  case today
  case yesterday
  /// The six days before yesterday.
  case thisWeek
  case earlier

  init(of date: Date, now: Date, calendar: Calendar) {
    let today = calendar.startOfDay(for: now)
    let day = calendar.startOfDay(for: date)
    let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
    switch daysAgo {
    case ...0: self = .today
    case 1: self = .yesterday
    case 2...7: self = .thisWeek
    default: self = .earlier
    }
  }

  var title: String {
    switch self {
    case .today: String(localized: "Today", bundle: .module)
    case .yesterday: String(localized: "Yesterday", bundle: .module)
    case .thisWeek: String(localized: "This Week", bundle: .module)
    case .earlier: String(localized: "Earlier", bundle: .module)
    }
  }

  /// `notifications`, newest first, split into their sections in order. Empty sections are left out.
  static func group(
    _ notifications: [InboxNotification],
    now: Date = .now,
    calendar: Calendar = .current
  ) -> [(section: NotificationSection, notifications: [InboxNotification])] {
    var groups: [(section: NotificationSection, notifications: [InboxNotification])] = []
    for notification in notifications {
      let section = NotificationSection(of: notification.createdAt, now: now, calendar: calendar)
      if groups.last?.section == section {
        groups[groups.count - 1].notifications.append(notification)
      } else {
        groups.append((section, [notification]))
      }
    }
    return groups
  }
}
