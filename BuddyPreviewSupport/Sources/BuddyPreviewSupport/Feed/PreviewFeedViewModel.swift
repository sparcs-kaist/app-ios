//
//  PreviewFeedViewModel.swift
//  BuddyFeature
//

#if DEBUG
import Foundation
import Observation
import BuddyDomain

@MainActor
@Observable
public final class PreviewFeedViewModel: FeedViewModelProtocol {
  public var state: FeedViewState
  public var posts: [FeedPost]
  public var alertState: AlertState?
  public var isAlertPresented: Bool = false
  public var isLoadingMore: Bool = false
  public var unreadNotificationCount: Int
  public var openedPosts: [String: FeedPost] = [:]

  public init(state: FeedViewState = .loaded, posts: [FeedPost] = [], unreadNotificationCount: Int = 0) {
    self.state = state
    self.posts = posts
    self.unreadNotificationCount = unreadNotificationCount
  }

  public func signOut() async throws {}
  public func fetchInitialData() async {}
  public func loadNextPage() async {}
  public func deletePost(postID: String) async {}

  public func loadPost(id: String) async throws {}
  public func refreshPost(id: String) async {}
  public func openSettingsTapped() {}
  public func openNotificationsTapped() {}
  public func refreshFeed() async {}
  public func writeFeedButtonTapped() {}
}
#endif
