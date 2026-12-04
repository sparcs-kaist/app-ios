//
//  NotificationSectionTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Testing
import Foundation
@testable import BuddyFeatureFeed
@testable import BuddyDomain

@Suite("Notification sections")
struct NotificationSectionTests {
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar
  }()

  /// 4 December 2026, 00:30 in Seoul: just after midnight, where "an hour ago" is yesterday.
  private var now: Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 0, minute: 30))!
  }

  private func notification(_ id: String, hoursAgo: Double) -> InboxNotification {
    InboxNotification(
      id: id, kind: .feedComment(name: nil), title: nil, body: nil, destination: nil,
      isRead: false, createdAt: now.addingTimeInterval(-hoursAgo * 3600)
    )
  }

  @Test func sectionsFollowCalendarDaysNotElapsedTime() {
    #expect(NotificationSection(of: now.addingTimeInterval(-10 * 60), now: now, calendar: calendar) == .today)
    #expect(NotificationSection(of: now.addingTimeInterval(-3600), now: now, calendar: calendar) == .yesterday)
    #expect(NotificationSection(of: now.addingTimeInterval(-25 * 3600), now: now, calendar: calendar) == .thisWeek)
    #expect(NotificationSection(of: now.addingTimeInterval(-6 * 24 * 3600), now: now, calendar: calendar) == .thisWeek)
    #expect(NotificationSection(of: now.addingTimeInterval(-8 * 24 * 3600), now: now, calendar: calendar) == .earlier)
  }

  @Test func groupsKeepOrderAndSkipEmptySections() {
    let groups = NotificationSection.group(
      [
        notification("a", hoursAgo: 0.1),
        notification("b", hoursAgo: 0.2),
        notification("c", hoursAgo: 24 * 10),
        notification("d", hoursAgo: 24 * 30),
      ],
      now: now,
      calendar: calendar
    )

    #expect(groups.map(\.section) == [.today, .earlier])
    #expect(groups.map { $0.notifications.map(\.id) } == [["a", "b"], ["c", "d"]])
  }

  @Test func noNotificationsMakeNoSections() {
    #expect(NotificationSection.group([], now: now, calendar: calendar).isEmpty)
  }
}
