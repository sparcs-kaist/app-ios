//
//  FeedView.swift
//  soap
//
//  Created by Soongyu Kwon on 17/08/2025.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import BuddyFeatureSettings
import BuddyPreviewSupport
import FirebaseAnalytics

public struct FeedView: View {
  @State private var viewModel: FeedViewModelProtocol = FeedViewModel()
  /// The post open over the tab bar.
  @Binding private var openedPostID: String?
  @State private var path = NavigationPath()
  /// The comment to show on the post being opened, such as from a comment notification.
  @Binding private var commentTarget: CommentTarget<String>?
  @Namespace private var namespace

  @State private var showSettingsSheet: Bool = false
  @State private var showNotificationsSheet: Bool = false
  @State private var showComposeView: Bool = false
  @State private var scrolledPostID: String? = nil
  @State private var deletedPostID: String?

  @State private var spoilerContents = SpoilerContents()
  @State private var imageAspects = FeedImageAspects()
  @State private var columnWidth: CGFloat = 0

  /// Shows a Search button in the toolbar. Set on iPhone, where search is not a tab of its own.
  private let onSearch: (() -> Void)?

  public init(
    _ viewModel: FeedViewModelProtocol = FeedViewModel(),
    openedPostID: Binding<String?>,
    commentTarget: Binding<CommentTarget<String>?> = .constant(nil),
    onSearch: (() -> Void)? = nil
  ) {
    self._viewModel = State(initialValue: viewModel)
    self._openedPostID = openedPostID
    self._commentTarget = commentTarget
    self.onSearch = onSearch
  }

  /// Opens what a notification in the list is about: a Feed post here, an Ara post on the Boards tab.
  private func open(_ destination: InboxNotification.Destination) {
    switch destination {
    case .feedPost(let id, let commentID):
      commentTarget = CommentTarget(postID: id, commentID: commentID)
      openedPostID = id
      refreshPost(id: id)
    case .araPost(let id, let commentID):
      PendingDeepLink.post(.araPost(id: id, commentID: commentID))
    }
  }

  private func refreshPost(id: String) {
    deletedPostID = nil
    Task { await viewModel.refreshPost(id: id) }
  }

  public var body: some View {
    feedList
      .scrollEdgeEffectStyle(.soft, for: .top)
      // The logo stands in for the title, which still names the screen for VoiceOver.
      .navigationTitle(Text("Feed", bundle: .module))
      .toolbarTitleDisplayMode(.inline)
      .pushOverTabBar(item: openedPost) { opened in
        // Another post may take its place, such as from a notification.
        let postID = openedPostID ?? opened.postID
        PushOverTabBarStack(path: $path, backTitle: Text("Feed", bundle: .module)) {
          postDestination(postID: postID)
            .id(postID)
        }
        .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { notification in
          if case .feedPost = notification.object as? DeepLink { return }
          // Anything else opens in another tab, underneath.
          openedPostID = nil
        }
      }
      .onChange(of: viewModel.posts.map(\.id), initial: true) {
        imageAspects.prefetch(viewModel.posts)
      }
      // A comment that never turned up isn't scrolled to when the post is next opened.
      .onChange(of: openedPostID == nil) { _, isClosed in
        if isClosed { commentTarget = nil }
      }
      .task {
        guard viewModel.state == .loading else { return }
        await viewModel.fetchInitialData()
      }
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Menu(String(localized: "More", bundle: .module), systemImage: "ellipsis") {
            Button {
              viewModel.openNotificationsTapped()
              showNotificationsSheet = true
            } label: {
              Label(String(localized: "Notifications", bundle: .module), systemImage: "bell")
              // Menu rows don't draw badges, so the count is the row's subtitle.
              if viewModel.unreadNotificationCount > 0 {
                Text("\(viewModel.unreadNotificationCount) unread", bundle: .module)
              }
            }

            Button(String(localized: "Settings", bundle: .module), systemImage: "gear") {
              viewModel.openSettingsTapped()
              showSettingsSheet = true
            }
          }
          // Unread notifications are inside the menu, so the menu shows that there are some.
          .badge(viewModel.unreadNotificationCount)
        }
        // Notifications and Settings both zoom out of the menu they're chosen from.
        .matchedTransitionSource(id: "MoreMenu", in: namespace)

        ToolbarItem(placement: .principal) {
          Image("BuddyIcon", bundle: .module)
            .resizable()
            .scaledToFit()
            .frame(height: 28)
            .accessibilityLabel(Text("Buddy", bundle: .module))
            .accessibilityAddTraits(.isHeader)
        }
        .sharedBackgroundVisibility(.hidden)

        if let onSearch {
          ToolbarItem(placement: .topBarTrailing) {
            Button(String(localized: "Search", bundle: .module), systemImage: "magnifyingglass", action: onSearch)
          }

          ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }

        ToolbarItem(placement: .topBarTrailing) {
          Button(String(localized: "Write", bundle: .module), systemImage: "square.and.pencil") {
            viewModel.writeFeedButtonTapped()
            showComposeView = true
          }
        }
        .keptOutOfOverflow()
        .matchedTransitionSource(id: "ComposeView", in: namespace)
      }
      // Something opened from a notification or a link would otherwise open underneath these.
      // Compose stays, so a draft isn't lost.
      .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { notification in
        showNotificationsSheet = false
        showSettingsSheet = false
        if case .feedPost(let id, _) = notification.object as? DeepLink {
          refreshPost(id: id)
        }
      }
      .sheet(isPresented: $showSettingsSheet) {
        SettingsView()
          .presentationDragIndicator(.visible)
          .navigationTransition(.zoom(sourceID: "MoreMenu", in: namespace))
      }
      .sheet(isPresented: $showNotificationsSheet) {
        NotificationsView { destination in
          open(destination)
        }
        .presentationDragIndicator(.visible)
        .navigationTransition(.zoom(sourceID: "MoreMenu", in: namespace))
      }
      .sheet(isPresented: $showComposeView, onDismiss: {
        Task {
          await viewModel.fetchInitialData()
        }
      }) {
        FeedPostComposeView()
          .navigationTransition(.zoom(sourceID: "ComposeView", in: namespace))
          .interactiveDismissDisabled()
      }
      .failureAlert(viewModel.alertState, isPresented: $viewModel.isAlertPresented)
      .background {
        BackgroundGradientView(color: .accentColor)
          .ignoresSafeArea()
      }
      .analyticsScreen(name: "Feed", class: String(describing: Self.self))
  }

  private var openedPost: Binding<OpenedPost?> {
    Binding(
      get: { openedPostID.map(OpenedPost.init) },
      set: { openedPostID = $0?.postID }
    )
  }

  @ViewBuilder
  private func postDestination(postID: String) -> some View {
    if let post = postBinding(id: postID) {
      FeedPostView(post: post, commentTarget: $commentTarget, onDelete: {
        deletedPostID = postID
        await viewModel.deletePost(postID: postID)
      })
      .environment(spoilerContents)
      .environment(imageAspects)
    } else if postID != deletedPostID {
      // Not in the loaded Feed, such as an older post a notification is about.
      FeedPostLoadingView(postID: postID) {
        try await viewModel.loadPost(id: postID)
      }
    }
  }

  /// Resolve by ID so a refresh or deletion cannot redirect a detail's writes
  /// to a different row.
  private func postBinding(id: String) -> Binding<FeedPost>? {
    if let post = viewModel.posts.first(where: { $0.id == id }) {
      return Binding(
        get: { viewModel.posts.first(where: { $0.id == id }) ?? post },
        set: { newValue in
          guard let index = viewModel.posts.firstIndex(where: { $0.id == id }) else { return }
          viewModel.posts[index] = newValue
        }
      )
    }
    guard let post = viewModel.openedPosts[id] else { return nil }
    return Binding(
      get: { viewModel.openedPosts[id] ?? post },
      set: { viewModel.openedPosts[id] = $0 }
    )
  }

  private var feedList: some View {
    ScrollView {
      LazyVStack(spacing: 0) {
        switch viewModel.state {
        case .loading:
          loadingView
        case .loaded:
          contentView
        case .error(let message):
          LoadFailedView(String(localized: "Unable to Load Feed", bundle: .module), message: message) {
            await viewModel.fetchInitialData()
          }
          .containerRelativeFrame(.vertical)
        }
      }
      .scrollTargetLayout()
      .animation(.spring, value: viewModel.posts.map(\.id))
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { columnWidth = $0 }
      .environment(\.feedColumnWidth, columnWidth)
      .environment(imageAspects)
      .contentWidth()
    }
    // Keep the visible post anchored when rows reflow after a resize.
    .scrollPosition(id: $scrolledPostID, anchor: .top)
    .disabled(viewModel.state == .loading)
    .refreshable {
      await viewModel.refreshFeed()
      // The scroll position would otherwise hold on to the post that was on
      // top, hiding any new posts above it.
      scrolledPostID = viewModel.posts.first?.id
    }
  }

  @ViewBuilder
  private var contentView: some View {
    ForEach($viewModel.posts) { $post in
      VStack(spacing: 0) {
        Button {
          openedPostID = post.id
        } label: {
          FeedPostRow(post: $post, onPostDeleted: { postID in
            Task {
              await viewModel.deletePost(postID: postID)
            }
          }, onComment: nil)
          .environment(spoilerContents)
          .contentShape(.rect)
        }
        .padding(.vertical)
        .buttonStyle(.plain)
        .onAppear {
          let index = viewModel.posts.firstIndex(where: { $0.id == post.id }) ?? 0
          let threshold = Int(Double(viewModel.posts.count) * 0.6)
          if index >= threshold {
            Task { await viewModel.loadNextPage() }
          }
        }

        Divider()
          .padding(.horizontal)
      }
      .id(post.id)
    }

    if viewModel.isLoadingMore {
      ProgressView()
        .padding()
    }
  }

  private var loadingView: some View {
    ForEach(.constant(FeedPost.mockList)) { $post in
      FeedPostRow(post: $post, onPostDeleted: nil, onComment: nil)
        .environment(spoilerContents)
        .padding(.vertical)

      Divider()
        .padding(.horizontal)
    }
    .redacted(reason: .placeholder)
  }

}

/// The post open over the tab bar: the same screen whichever post it is.
private struct OpenedPost: Identifiable {
  let postID: String
  var id: String { "post" }
}

private extension ToolbarContent {
  /// Keeps Write in the bar when a short, vertical bar (the outer display of
  /// iPhone Duo in landscape) runs out of room and folds items into its
  /// overflow menu. `visibilityPriority` is iOS 27.0; earlier systems have no
  /// such overflow.
  @MainActor @ToolbarContentBuilder
  func keptOutOfOverflow() -> some ToolbarContent {
    if #available(iOS 27.0, *) {
      visibilityPriority(.high)
    } else {
      self
    }
  }
}

#if DEBUG
// MARK: - Previews

#Preview("Loading") {
  NavigationStack {
    FeedView(PreviewFeedViewModel(state: .loading, posts: FeedPost.mockList), openedPostID: .constant(nil))
  }
}

#Preview("Loaded") {
  NavigationStack {
    FeedView(PreviewFeedViewModel(state: .loaded, posts: FeedPost.mockList), openedPostID: .constant(nil))
  }
}

#Preview("Error") {
  NavigationStack {
    FeedView(PreviewFeedViewModel(state: .error(message: "Something went wrong")), openedPostID: .constant(nil))
  }
}

#Preview("Empty") {
  NavigationStack {
    FeedView(PreviewFeedViewModel(state: .loaded, posts: []), openedPostID: .constant(nil))
  }
}
#endif

/// Fetches a post the Feed hasn't loaded; the post's own view replaces this once it arrives.
private struct FeedPostLoadingView: View {
  let postID: String
  let load: () async throws -> Void

  @State private var errorMessage: String?

  var body: some View {
    Group {
      if let errorMessage {
        LoadFailedView(String(localized: "Unable to Load Post", bundle: .module), message: errorMessage) {
          await fetch()
        }
      } else {
        ProgressView()
      }
    }
    .task(id: postID) { await fetch() }
  }

  private func fetch() async {
    errorMessage = nil
    do {
      try await load()
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
