//
//  MockNotificationInboxRepository.swift
//  BuddyTestSupport
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import BuddyDomain

public final class MockNotificationInboxRepository: NotificationInboxRepositoryProtocol, @unchecked Sendable {
  /// Pages returned in turn; the last one repeats once they run out.
  public var fetchNotificationsResults: [Result<InboxNotificationPage, Error>] = [
    .success(InboxNotificationPage(items: [], nextCursor: nil))
  ]
  public var fetchUnreadCountResult: Result<Int, Error> = .success(0)
  public var markReadResult: Result<Void, Error> = .success(())
  public var markAllReadResult: Result<Void, Error> = .success(())
  /// Awaited before a page is returned, to hold it while the test does something else.
  public var beforeReturningNotifications: (@Sendable () async -> Void)?

  public private(set) var requestedCursors: [String?] = []
  public private(set) var markedReadIDs: [String] = []
  public private(set) var markAllReadCallCount = 0

  public init() { }

  public func fetchNotifications(cursor: String?, limit: Int) async throws -> InboxNotificationPage {
    let index = min(requestedCursors.count, fetchNotificationsResults.count - 1)
    requestedCursors.append(cursor)
    let result = fetchNotificationsResults[index]
    await beforeReturningNotifications?()
    return try result.get()
  }

  public func fetchUnreadCount() async throws -> Int {
    try fetchUnreadCountResult.get()
  }

  public func markRead(id: String) async throws {
    markedReadIDs.append(id)
    try markReadResult.get()
  }

  public func markAllRead() async throws {
    markAllReadCallCount += 1
    try markAllReadResult.get()
  }
}
