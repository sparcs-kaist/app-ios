//
//  UserPostListView.swift
//  soap
//
//  Created by Soongyu Kwon on 16/08/2025.
//

import Foundation
import SwiftUI
import Observation
import BuddyDomain
import BuddyPreviewSupport
import FirebaseAnalytics
import BuddyFeatureShared

struct UserPostListView: View {
  @State private var viewModel: UserPostListViewModelProtocol

  @State private var loadedInitialPost: Bool = false
  @State private var searchText: String = ""
  @State private var selectedPost: AraPost?

  init(user: AraPostAuthor) {
    _viewModel = State(initialValue: UserPostListViewModel(user: user))
  }

  init(viewModel: UserPostListViewModelProtocol) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    Group {
      if !viewModel.searchKeyword.isEmpty && viewModel.posts.isEmpty {
        ContentUnavailableView.search(text: viewModel.searchKeyword)
      } else {
        switch viewModel.state {
        case .loading:
          PostList(posts: nil)
            .scrollContentWidth()
        case .loaded(let posts):
          PostList(
            posts: posts,
            isLoadingMore: viewModel.isLoadingMore,
            onRefresh: {
              await viewModel.fetchInitialPosts()
            },
            onLoadMore: {
              Task { await viewModel.loadNextPage() }
            },
            // This list is itself pushed with `navigationDestination(item:)` (from a post's
            // author), so its posts are pushed the same way to land on top of it.
            onSelect: { selectedPost = $0 }
          )
          .scrollContentWidth()
        case .error(let message):
          ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "wifi.exclamationmark", description: Text(message))
        }
      }
    }
    .navigationDestination(item: $selectedPost) { post in
      PostView(post: post)
        .addKeyboardVisibilityToEnvironment()
        .onAppear {
          viewModel.markRead(postID: post.id)
        }
        .onDisappear {
          viewModel.refreshItem(postID: post.id)
        }
    }
    .disabled(viewModel.state == .loading)
    .navigationTitle(viewModel.user.profile.nickname)
    .toolbar(.hidden, for: .tabBar)
    .toolbar {
      DefaultToolbarItem(kind: .search, placement: .bottomBar)
    }
    .task {
      if !loadedInitialPost {
        viewModel.bind()
        await viewModel.fetchInitialPosts()
        loadedInitialPost = true
      }
    }
    .searchable(text: $viewModel.searchKeyword)
    .analyticsScreen(name: "Ara User Post List", class: String(describing: Self.self))
  }
}

#if DEBUG
#Preview("Loading State") {
  NavigationStack {
    UserPostListView(viewModel: PreviewUserPostListViewModel(
      state: .loading,
      user: .previewAuthor
    ))
  }
}

#Preview("Loaded State") {
  NavigationStack {
    UserPostListView(viewModel: PreviewUserPostListViewModel(
      state: .loaded(posts: AraPost.mockList),
      user: .previewAuthor,
      posts: AraPost.mockList
    ))
  }
}

#Preview("Error State") {
  NavigationStack {
    UserPostListView(viewModel: PreviewUserPostListViewModel(
      state: .error(message: "Something went wrong"),
      user: .previewAuthor
    ))
  }
}

#Preview("Empty Search") {
  NavigationStack {
    UserPostListView(viewModel: PreviewUserPostListViewModel(
      state: .loaded(posts: []),
      user: .previewAuthor,
      posts: [],
      searchKeyword: "no results"
    ))
  }
}
#endif
