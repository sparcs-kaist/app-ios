//
//  NotificationInboxRepositoryProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation

/// The notification list Buddy's backend keeps for the signed-in account.
public protocol NotificationInboxRepositoryProtocol: Sendable {
  /// Notifications newest first, from `cursor`, or from the newest when it's `nil`.
  func fetchNotifications(cursor: String?, limit: Int) async throws -> InboxNotificationPage
  func fetchUnreadCount() async throws -> Int
  func markRead(id: String) async throws
  func markAllRead() async throws
}
