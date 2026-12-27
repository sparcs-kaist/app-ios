//
//  FeedViewModelProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 07/02/2026.
//

import SwiftUI

@MainActor
public protocol FeedViewModelProtocol: Observable {
  var state: FeedViewState { get }
  var posts: [FeedPost] { get set }
  /// Posts opened by id that aren't in `posts`, such as one a notification is about.
  var openedPosts: [String: FeedPost] { get set }
  var alertState: AlertState? { get }
  var isAlertPresented: Bool { get set }
  var isLoadingMore: Bool { get }
  /// Notifications in the list behind the bell button that you haven't read.
  var unreadNotificationCount: Int { get }

  func fetchInitialData() async
  func loadNextPage() async
  func deletePost(postID: String) async
  /// Fetches a post that isn't in `posts` into `openedPosts`.
  func loadPost(id: String) async throws
  /// Fetches a post already in `posts` or `openedPosts` again.
  func refreshPost(id: String) async

  func openSettingsTapped()
  func openNotificationsTapped()
  func refreshFeed() async
  func writeFeedButtonTapped()
}
