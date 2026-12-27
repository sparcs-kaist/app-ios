//
//  NotificationInboxRepository.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import BuddyDomain
import Moya

public final class NotificationInboxRepository: NotificationInboxRepositoryProtocol, @unchecked Sendable {
  private let provider: MoyaProvider<NotificationInboxTarget>

  public init(provider: MoyaProvider<NotificationInboxTarget>) {
    self.provider = provider
  }

  public func fetchNotifications(cursor: String?, limit: Int) async throws -> InboxNotificationPage {
    let response = try await provider.request(.notifications(cursor: cursor, limit: limit))
    return try response.map(InboxNotificationsDTO.self).toModel()
  }

  public func fetchUnreadCount() async throws -> Int {
    let response = try await provider.request(.unreadCount)
    return try response.map(InboxUnreadCountDTO.self).count
  }

  public func markRead(id: String) async throws {
    _ = try await provider.request(.markRead(id: id))
  }

  public func markAllRead() async throws {
    _ = try await provider.request(.markAllRead)
  }
}
