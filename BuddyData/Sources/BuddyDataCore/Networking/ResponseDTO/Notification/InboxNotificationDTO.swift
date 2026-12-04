//
//  InboxNotificationDTO.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import BuddyDomain

struct InboxNotificationsDTO: Decodable {
  let items: [InboxNotificationDTO]
  let nextCursor: String?

  enum CodingKeys: String, CodingKey {
    case items
    case nextCursor = "next_cursor"
  }

  func toModel() -> InboxNotificationPage {
    InboxNotificationPage(items: items.map { $0.toModel() }, nextCursor: nextCursor)
  }
}

struct InboxNotificationDTO: Decodable {
  let id: String
  let category: String
  let title: String?
  let body: String?
  let subtitleLocArgs: [String]?
  let data: [String: String]?
  let isRead: Bool
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case category
    case title
    case body
    case subtitleLocArgs = "subtitle_loc_args"
    case data
    case isRead = "is_read"
    case createdAt = "created_at"
  }

  func toModel() -> InboxNotification {
    InboxNotification(
      id: id,
      kind: InboxNotification.Kind(category: category, subtitleLocArgs: subtitleLocArgs ?? []),
      title: title,
      body: body,
      destination: InboxNotification.Destination(category: category, data: data ?? [:]),
      isRead: isRead,
      createdAt: createdAt.toDate() ?? Date(),
      postTitle: InboxNotification.postTitle(from: data ?? [:])
    )
  }
}

struct InboxUnreadCountDTO: Decodable {
  let count: Int
}
