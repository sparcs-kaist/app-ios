//
//  NotificationInboxStoreProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation

/// How many notifications in the Feed tab's list you haven't read, for the badge on its button.
///
/// Fetched from the server as the app opens, when you sign in, whenever it comes back to the
/// foreground and when a Feed or Ara push arrives. Reading notifications lowers it straight away.
/// It isn't part of the app icon's badge, which is Taxi's alone.
@MainActor
public protocol NotificationInboxStoreProtocol: AnyObject, Observable {
  var unreadCount: Int { get }

  /// Replaces the count with the server's.
  func refresh() async
  /// Marks the notification read on the server and lowers the count, if it was unread.
  func markRead(id: String, wasUnread: Bool) async throws
  /// Marks every notification read on the server and clears the count.
  func markAllRead() async throws
}
