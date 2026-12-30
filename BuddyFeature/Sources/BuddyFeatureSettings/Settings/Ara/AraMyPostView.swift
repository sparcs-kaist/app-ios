//
//  AraMyPostView.swift
//  soap
//
//  Created by 하정우 on 8/28/25.
//

import Foundation
import SwiftUI
import BuddyDomain
import FirebaseAnalytics
import BuddyFeatureShared
import BuddyFeaturePost

struct AraMyPostView: View {
  @State private var vm: AraMyPostViewModelProtocol
  @State private var loadedInitialPosts: Bool = false
  @State private var selectedPost: AraPost?
  
  init(user: AraUser?, type: AraMyPostViewModel.PostType = .all) {
    _vm = State(initialValue: AraMyPostViewModel(user: user, type: type))
  }
  
  var body: some View {
    Group {
      switch vm.type {
      case .all:
        myPostView
      case .bookmark:
        bookmarkedPostView
      }
    }
    .navigationDestination(item: $selectedPost) { post in
      PostView(post: post)
        .addKeyboardVisibilityToEnvironment()
        .onAppear {
          vm.markRead(postID: post.id)
        }
        .onDisappear {
          vm.refreshItem(postID: post.id)
        }
    }
    .analyticsScreen(name: "Ara My Post", class: String(describing: Self.self))
  }
  
  private var myPostView: some View {
    Group {
      switch vm.state {
      case .loading:
        loadingView
      case .loaded:
        if !vm.searchKeyword.isEmpty && vm.posts.isEmpty {
          ContentUnavailableView.search(text: vm.searchKeyword)
        } else {
          loadedView
        }
      case .error(let message):
        ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "wifi.exclamationmark", description: Text(message))
      }
    }
    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
    .task {
      if !loadedInitialPosts {
        vm.bind()
        await vm.fetchInitialPosts()
        loadedInitialPosts = true
      }
    }
    .searchable(text: $vm.searchKeyword)
  }
  
  private var bookmarkedPostView: some View {
    Group {
      switch vm.state {
      case .loading:
        loadingView
      case .loaded:
        loadedView
      case .error(let message):
        ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "wifi.exclamationmark", description: Text(message))
      }
    }
    .task {
      await vm.fetchInitialPosts()
    }
  }
  
  private var loadingView: some View {
    PostList(posts: AraPost.mockList)
      .redacted(reason: .placeholder)
      .scrollContentWidth()
  }
  
  private var loadedView: some View {
    PostList(
      posts: vm.posts,
      isLoadingMore: vm.isLoadingMore,
      onRefresh: {
        await vm.fetchInitialPosts()
      },
      onLoadMore: {
        Task { await vm.loadNextPage() }
      },
      // This list is itself pushed with a `destination:` link (from Ara settings), so a post
      // pushed as a value would open beneath it.
      onSelect: { selectedPost = $0 }
    )
    // Capped like PostListView, so on a wide screen posts read as one column.
    .scrollContentWidth()
  }
}
