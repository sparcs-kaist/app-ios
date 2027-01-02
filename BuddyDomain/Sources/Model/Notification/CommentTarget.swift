//
//  CommentTarget.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation

/// A comment to show once its post opens, such as the one a notification is about.
public struct CommentTarget<ID: Hashable & Sendable>: Equatable, Sendable {
  public let postID: ID
  public let commentID: ID

  /// `nil` without a comment, for a link to the post alone.
  public init?(postID: ID, commentID: ID?) {
    guard let commentID else { return nil }
    self.postID = postID
    self.commentID = commentID
  }
}
