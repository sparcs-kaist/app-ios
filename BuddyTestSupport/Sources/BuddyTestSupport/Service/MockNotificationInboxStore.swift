//
//  MockNotificationInboxStore.swift
//  BuddyTestSupport
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import Observation
import BuddyDomain

@MainActor
@Observable
public final class MockNotificationInboxStore: NotificationInboxStoreProtocol {
  public var unreadCount: Int = 0
  public var markAllReadError: Error?
  public var markReadError: Error?
  /// Awaited before a mark finishes, to hold it while the test does something else.
  public var beforeFinishingMarkRead: (@MainActor () async -> Void)?

  public private(set) var refreshCallCount = 0
  public private(set) var markedRead: [(id: String, wasUnread: Bool)] = []
  public private(set) var markAllReadCallCount = 0

  public init() { }

  public func refresh() async {
    refreshCallCount += 1
  }

  public func markRead(id: String, wasUnread: Bool) async throws {
    markedRead.append((id, wasUnread))
    await beforeFinishingMarkRead?()
    if let markReadError { throw markReadError }
    if wasUnread { unreadCount = max(0, unreadCount - 1) }
  }

  public func markAllRead() async throws {
    markAllReadCallCount += 1
    if let markAllReadError { throw markAllReadError }
    unreadCount = 0
  }
}
