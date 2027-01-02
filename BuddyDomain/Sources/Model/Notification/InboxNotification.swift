//
//  InboxNotification.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation

/// A notification in the list on the Feed tab: comments and replies on your Feed and Ara posts.
/// Buddy's backend keeps them whether or not their push reached this device. Taxi's are left out,
/// as its chats show them.
public struct InboxNotification: Identifiable, Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    /// Someone commented on your Feed post. `name` is `nil` for an anonymous comment.
    case feedComment(name: String?)
    /// Someone replied to your Feed comment. `name` is `nil` for an anonymous reply.
    case feedReply(name: String?)
    /// Someone commented on your Ara post. `name` is `nil` on anonymous boards.
    case araComment(name: String?)
    /// Someone replied to your Ara comment. `name` is `nil` on anonymous boards.
    case araReply(name: String?)
    /// A kind this version of the app doesn't know, shown with the server's own text.
    case other
  }

  /// What a notification opens: the post, and the comment or reply on it, if the server says which.
  public enum Destination: Equatable, Sendable {
    case feedPost(id: String, commentID: String? = nil)
    case araPost(id: Int, commentID: Int? = nil)
  }

  public let id: String
  public let kind: Kind
  /// The server's title, for kinds the app can't word itself.
  public let title: String?
  /// The comment or reply.
  public let body: String?
  /// The post it's on: an Ara post's title, or the start of a Feed post, which has none.
  public let postTitle: String?
  public let destination: Destination?
  public var isRead: Bool
  public let createdAt: Date

  public init(
    id: String,
    kind: Kind,
    title: String?,
    body: String?,
    destination: Destination?,
    isRead: Bool,
    createdAt: Date,
    postTitle: String? = nil
  ) {
    self.id = id
    self.kind = kind
    self.title = title
    self.body = body
    self.postTitle = postTitle
    self.destination = destination
    self.isRead = isRead
    self.createdAt = createdAt
  }
}

public extension InboxNotification.Destination {
  /// Where a Feed or Ara notification leads, from the category and data its push and its entry in
  /// the list both carry. `nil` for any other notification, such as Taxi's.
  init?(category: String?, data: [String: String]) {
    switch category {
    case NotificationCategory.feedComment.rawValue, NotificationCategory.feedReply.rawValue:
      guard let postID = data["post_id"], !postID.isEmpty else { return nil }
      self = .feedPost(id: postID, commentID: data["comment_id"].flatMap { $0.isEmpty ? nil : $0 })
    case NotificationCategory.araComment.rawValue, NotificationCategory.araReply.rawValue:
      guard let articleID = data["article_id"].flatMap(Int.init) else { return nil }
      self = .araPost(id: articleID, commentID: data["comment_id"].flatMap(Int.init))
    default:
      return nil
    }
  }
}

public extension InboxNotification.Kind {
  /// The kind of a notification in Buddy's category, with the commenter's name, which the server
  /// sends as the subtitle's only argument and leaves out when the comment is anonymous.
  init(category: String, subtitleLocArgs: [String]) {
    let name = subtitleLocArgs.first
    switch category {
    case NotificationCategory.feedComment.rawValue: self = .feedComment(name: name)
    case NotificationCategory.feedReply.rawValue: self = .feedReply(name: name)
    case NotificationCategory.araComment.rawValue: self = .araComment(name: name)
    case NotificationCategory.araReply.rawValue: self = .araReply(name: name)
    default: self = .other
    }
  }
}

public extension InboxNotification {
  /// The post's title from a notification's data, as Ara (`article_title`) and the Feed
  /// (`post_preview`) send it. `nil` when it's missing or blank, as for older notifications.
  static func postTitle(from data: [String: String]) -> String? {
    let title = (data["article_title"] ?? data["post_preview"])?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard let title, !title.isEmpty else { return nil }
    // A Feed post's start may run over several lines; the list shows one.
    return title.replacingOccurrences(of: "\n", with: " ")
  }
}

public struct InboxNotificationPage: Sendable {
  public let items: [InboxNotification]
  public let nextCursor: String?

  public var hasNext: Bool { nextCursor != nil }

  public init(items: [InboxNotification], nextCursor: String?) {
    self.items = items
    self.nextCursor = nextCursor
  }
}
