//
//  FeedPostUseCaseProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/02/2026.
//

import Foundation

public protocol FeedPostUseCaseProtocol: Sendable {
  func fetchPosts(cursor: String?, page: Int) async throws -> FeedPostPage
  /// One post by its id, such as one a notification is about that isn't in the loaded Feed.
  func fetchPost(postID: String) async throws -> FeedPost
  func writePost(request: FeedCreatePost) async throws
  func deletePost(postID: String) async throws
  func vote(postID: String, type: FeedVoteType) async throws
  func deleteVote(postID: String) async throws
  func reportPost(postID: String, reason: FeedReportType, detail: String) async throws
}
