//
//  FeedViewModelTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 06/02/2026.
//

import Testing
import SwiftUI
@testable import BuddyFeatureFeed
@testable import BuddyDomain
import BuddyTestSupport

@Suite("FeedViewModel Tests")
struct FeedViewModelTests {

  @Test("Initial state is loading")
  @MainActor
  func initialStateIsLoading() {
    setupFeedTestDependencies()
    defer { tearDownFeedTestDependencies() }
    let viewModel = FeedViewModel()
    #expect(viewModel.state == .loading)
    #expect(viewModel.posts.isEmpty)
  }

  @Test("fetchInitialData loads posts and sets state to loaded")
  @MainActor
  func fetchInitialDataSuccess() async {
    let mockUseCase = MockFeedPostUseCase()
    let posts = [
      FeedTestFixtures.makePost(id: "1"),
      FeedTestFixtures.makePost(id: "2")
    ]
    mockUseCase.fetchPostsResult = .success(FeedTestFixtures.makePostPage(
      posts: posts,
      nextCursor: "cursor-1",
      hasNext: true
    ))
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)

    let viewModel = FeedViewModel()

    await viewModel.fetchInitialData()

    #expect(viewModel.state == .loaded)
    #expect(viewModel.posts.count == 2)
    #expect(viewModel.posts[0].id == "1")
    #expect(viewModel.posts[1].id == "2")
    #expect(mockUseCase.fetchPostsCallCount == 1)

    tearDownFeedTestDependencies()
  }

  @Test("fetchInitialData error sets state to error")
  @MainActor
  func fetchInitialDataError() async {
    let mockUseCase = MockFeedPostUseCase()
    mockUseCase.fetchPostsResult = .failure(TestError.testFailure)
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)

    let viewModel = FeedViewModel()

    await viewModel.fetchInitialData()

    if case .error(let message) = viewModel.state {
      #expect(message.contains("Test failure") || !message.isEmpty)
    } else {
      Issue.record("Expected error state")
    }

    tearDownFeedTestDependencies()
  }

  @Test("A refresh that fails keeps the posts on screen and offers to try again")
  @MainActor
  func failedRefreshKeepsPosts() async {
    let mockUseCase = MockFeedPostUseCase()
    mockUseCase.fetchPostsResult = .success(FeedTestFixtures.makePostPage(posts: [FeedTestFixtures.makePost(id: "1")]))
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)
    defer { tearDownFeedTestDependencies() }

    let viewModel = FeedViewModel()
    await viewModel.fetchInitialData()

    mockUseCase.fetchPostsResult = .failure(NetworkError.noConnection)
    await viewModel.refreshFeed()

    #expect(viewModel.state == .loaded)
    #expect(viewModel.posts.map(\.id) == ["1"])
    #expect(viewModel.isAlertPresented)

    mockUseCase.fetchPostsResult = .success(FeedTestFixtures.makePostPage(posts: [FeedTestFixtures.makePost(id: "2")]))
    await viewModel.alertState?.retry?()
    #expect(viewModel.posts.map(\.id) == ["2"])
  }

  @Test("Trying again after the first load failed shows the posts")
  @MainActor
  func retryAfterFirstLoadFailed() async {
    let mockUseCase = MockFeedPostUseCase()
    mockUseCase.fetchPostsResult = .failure(NetworkError.noConnection)
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)
    defer { tearDownFeedTestDependencies() }

    let viewModel = FeedViewModel()
    await viewModel.fetchInitialData()
    #expect(viewModel.state == .error(message: NetworkError.noConnection.localizedDescription))
    #expect(!viewModel.isAlertPresented)

    mockUseCase.fetchPostsResult = .success(FeedTestFixtures.makePostPage(posts: [FeedTestFixtures.makePost(id: "1")]))
    await viewModel.fetchInitialData()
    #expect(viewModel.state == .loaded)
    #expect(viewModel.posts.count == 1)
  }

  @Test("deletePost removes post from list on success")
  @MainActor
  func deletePostSuccess() async {
    let mockUseCase = MockFeedPostUseCase()
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)

    let viewModel = FeedViewModel()

    // Simulate loaded state with posts
    viewModel.posts = [
      FeedTestFixtures.makePost(id: "1"),
      FeedTestFixtures.makePost(id: "2"),
      FeedTestFixtures.makePost(id: "3")
    ]

    await viewModel.deletePost(postID: "2")

    #expect(viewModel.posts.count == 2)
    #expect(viewModel.posts.contains { $0.id == "2" } == false)
    #expect(mockUseCase.deletePostCallCount == 1)
    #expect(mockUseCase.lastDeletePostID == "2")

    tearDownFeedTestDependencies()
  }

  @Test("deletePost shows alert on error")
  @MainActor
  func deletePostError() async {
    let mockUseCase = MockFeedPostUseCase()
    mockUseCase.deletePostResult = .failure(TestError.testFailure)
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)

    let viewModel = FeedViewModel()

    viewModel.posts = [
      FeedTestFixtures.makePost(id: "1")
    ]

    await viewModel.deletePost(postID: "1")

    // Post should still be in list since delete failed
    #expect(viewModel.posts.count == 1)
    #expect(viewModel.isAlertPresented == true)
    #expect(viewModel.alertState != nil)

    tearDownFeedTestDependencies()
  }

  @Test("loadPost fetches a post that isn't in the Feed, such as one a notification is about")
  @MainActor
  func loadPostNotInFeed() async throws {
    let mockUseCase = MockFeedPostUseCase()
    mockUseCase.fetchPostResult = .success(FeedTestFixtures.makePost(id: "old"))
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)
    defer { tearDownFeedTestDependencies() }

    let viewModel = FeedViewModel()
    try await viewModel.loadPost(id: "old")

    #expect(viewModel.openedPosts["old"]?.id == "old")
    #expect(viewModel.posts.isEmpty)

    await viewModel.deletePost(postID: "old")
    #expect(viewModel.openedPosts["old"] == nil)
  }

  @Test("refreshPost replaces the copy held, and drops it once the post is gone")
  @MainActor
  func refreshPost() async {
    let mockUseCase = MockFeedPostUseCase()
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)
    defer { tearDownFeedTestDependencies() }

    let viewModel = FeedViewModel()
    viewModel.posts = [FeedTestFixtures.makePost(id: "listed")]
    viewModel.openedPosts["old"] = FeedTestFixtures.makePost(id: "old")

    for id in ["listed", "old"] {
      var updated = FeedTestFixtures.makePost(id: id)
      updated.commentCount = 42
      mockUseCase.fetchPostResult = .success(updated)
      await viewModel.refreshPost(id: id)
    }
    #expect(viewModel.posts.map(\.commentCount) == [42])
    #expect(viewModel.openedPosts["old"]?.commentCount == 42)

    mockUseCase.fetchPostResult = .failure(TestError.testFailure)
    await viewModel.refreshPost(id: "old")
    #expect(viewModel.openedPosts["old"] != nil)

    mockUseCase.fetchPostResult = .failure(NetworkError.notFound)
    await viewModel.refreshPost(id: "old")
    #expect(viewModel.openedPosts["old"] == nil)
  }

  @Test("loadPost throws when the post can't be fetched")
  @MainActor
  func loadPostFails() async {
    let mockUseCase = MockFeedPostUseCase()
    mockUseCase.fetchPostResult = .failure(TestError.testFailure)
    setupFeedTestDependencies(feedPostUseCase: mockUseCase)
    defer { tearDownFeedTestDependencies() }

    let viewModel = FeedViewModel()
    await #expect(throws: (any Error).self) {
      try await viewModel.loadPost(id: "gone")
    }
    #expect(viewModel.openedPosts.isEmpty)
  }
}
