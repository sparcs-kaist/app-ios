//
//  PreviewFeedPostUseCase.swift
//  BuddyPreviewSupport
//

#if DEBUG
import Foundation
import BuddyDomain

public struct PreviewFeedPostUseCase: FeedPostUseCaseProtocol {
  public init() {}

  public func fetchPosts(cursor: String?, page: Int) async throws -> FeedPostPage {
    FeedPostPage(items: FeedPost.mockList, nextCursor: nil, hasNext: false)
  }

  public func fetchPost(postID: String) async throws -> FeedPost {
    guard let post = FeedPost.mockList.first(where: { $0.id == postID }) ?? FeedPost.mockList.first else {
      throw NetworkError.notFound
    }
    return post
  }

  public func writePost(request: FeedCreatePost) async throws {}
  public func deletePost(postID: String) async throws {}
  public func vote(postID: String, type: FeedVoteType) async throws {}
  public func deleteVote(postID: String) async throws {}
  public func reportPost(postID: String, reason: FeedReportType, detail: String) async throws {}
}
#endif
