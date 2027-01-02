//
//  BoardListView.swift
//  soap
//
//  Created by Soongyu Kwon on 03/06/2025.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import BuddyPreviewSupport
import FirebaseAnalytics

public struct BoardListView: View {
  @State private var viewModel: BoardListViewModelProtocol = BoardListViewModel()
  @Binding var deepLinkedPost: AraPost?
  /// The comment to show on `deepLinkedPost`, such as from a comment notification.
  @Binding private var commentTarget: CommentTarget<Int>?
  /// Why a linked post couldn't be opened.
  private let linkAlert: AlertState?
  @Binding private var isLinkAlertPresented: Bool
  /// The screen open over the tab bar.
  @State private var destination: BoardListDestination?
  @State private var path = NavigationPath()
  /// Whether a post is being written on it.
  @State private var isWritingPost = false
  /// Whether a link's post is waiting for the one being written.
  @State private var isLinkWaiting = false
  /// The sections as saved in Settings, watched so the list follows a change made there.
  @AppStorage(BoardListSectionStore.key) private var savedSections: Data?

  public init(
    _ viewModel: BoardListViewModelProtocol = BoardListViewModel(),
    deepLinkedPost: Binding<AraPost?> = .constant(nil),
    commentTarget: Binding<CommentTarget<Int>?> = .constant(nil),
    linkAlert: AlertState? = nil,
    isLinkAlertPresented: Binding<Bool> = .constant(false)
  ) {
    _viewModel = State(initialValue: viewModel)
    _deepLinkedPost = deepLinkedPost
    _commentTarget = commentTarget
    self.linkAlert = linkAlert
    _isLinkAlertPresented = isLinkAlertPresented
  }

  public var body: some View {
    ScrollView {
      LazyVStack(spacing: 20) {
        switch viewModel.state {
        case .loading:
          loadingView
            .redacted(reason: .placeholder)
            .disabled(true)
        case .loaded(let boards, let groups):
          loadedView(boards: boards, groups: groups)
        case .error(let message):
          ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "wifi.exclamationmark", description: Text(message))
        }
      }
      .padding()
      .contentWidth()
    }
    .background {
      BackgroundGradientView(color: .red)
        .ignoresSafeArea()
    }
    .background(Color.systemGroupedBackground)
    .disabled(viewModel.state == .loading)
    .navigationTitle(String(localized: "Boards", bundle: .module))
    .toolbarTitleDisplayMode(.inlineLarge)
    .onChange(of: savedSections) {
      viewModel.reloadSections()
    }
    .failureAlert(linkAlert, isPresented: destination == nil ? $isLinkAlertPresented : .constant(false))
    .pushOverTabBar(item: $destination, onDismiss: screenDidClose) { opened in
      PushOverTabBarStack(path: $path, backTitle: Text("Boards", bundle: .module)) {
        screen(for: destination ?? opened)
      }
      .environment(\.isWritingPost, $isWritingPost)
      // Here while a screen is open, since one on the list would close it.
      .failureAlert(linkAlert, isPresented: $isLinkAlertPresented)
      .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { notification in
        if case .araPost = notification.object as? DeepLink { return }
        // Anything else opens in another tab, underneath, unless a post is being written.
        if !isWritingPost { self.destination = nil }
      }
    }
    .onChange(of: deepLinkedPost, initial: true) { openLinkedPost() }
    .onChange(of: isWritingPost) {
      if !isWritingPost, isLinkWaiting { openLinkedPost() }
    }
    // A comment that never turned up isn't scrolled to when the post is next opened.
    .onChange(of: deepLinkedPost == nil) { _, isClosed in
      if isClosed { commentTarget = nil }
    }
    .analyticsScreen(name: "Board List", class: String(describing: Self.self))
    .task {
      await viewModel.fetchBoards()
    }
  }

  @ViewBuilder
  private func screen(for destination: BoardListDestination) -> some View {
    switch destination {
    case .board(let board):
      PostListView(board: board)
    case .highlight(let highlight):
      HighlightPostListView(highlight: highlight)
    case .post(let post):
      PostView(post: post)
        .addKeyboardVisibilityToEnvironment()
    case .linkedPost:
      if let deepLinkedPost {
        linkedPostView(deepLinkedPost)
      }
    }
  }

  private func linkedPostView(_ post: AraPost) -> some View {
    PostView(post: post, commentTarget: $commentTarget)
      .id(post.id)
      .addKeyboardVisibilityToEnvironment()
  }

  /// Opens the post of a link, in place of any screen that is open, once no post is being written.
  private func openLinkedPost() {
    guard deepLinkedPost != nil else { return }
    isLinkWaiting = isWritingPost
    guard !isWritingPost else { return }
    destination = .linkedPost
    if path.count > 1 { path.removeLast(path.count - 1) }
  }

  private func screenDidClose() {
    isWritingPost = false
    isLinkWaiting = false
    // Another may have been opened as it closed.
    if destination == nil { deepLinkedPost = nil }
    // The list stays on screen behind, so its own task doesn't run again on going back to it.
    Task { await viewModel.fetchBoards() }
  }

  @ViewBuilder
  func loadedView(boards: [AraBoard], groups: [AraBoardGroup]) -> some View {
    let boardsByGroup = Dictionary(grouping: boards, by: { $0.group.id })
    ForEach(viewModel.sections) { section in
      self.section(section, boards: boards)
    }
    ForEach(groups) { group in
      ListGlassSection(
        header: Label(group.name.localized(), systemImage: group.symbolName)
      ) {
        ForEach(boardsByGroup[group.id] ?? []) { board in
          Button {
            destination = .board(board)
          } label: {
            HStack {
              Text(board.name.localized())
                .multilineTextAlignment(.leading)
              Spacer()
              if viewModel.boardsWithNewPosts.contains(board.id) {
                Circle()
                  .fill(Color.accentColor)
                  .frame(width: 8, height: 8)
                  .accessibilityLabel(Text("New Posts", bundle: .module))
                  .transition(.scale.combined(with: .opacity))
              }
              Image(systemName: "chevron.right")
                .opacity(0.3)
            }
          }
          .tint(.primary)
        }
      }
      .id(group.id)
    }
    .animation(.snappy, value: viewModel.boardsWithNewPosts)
  }

  /// One of the reader's sections. A board's posts preview as a list, Market's as a shelf; a
  /// board that's gone or can't be read is left out.
  @ViewBuilder
  private func section(_ section: BoardListSection, boards: [AraBoard]) -> some View {
    let posts = viewModel.posts(for: section)
    switch section {
    case .trending:
      highlight(.trending, posts: posts)
    case .latest:
      highlight(.latest(boardIDs: BoardListViewModel.latestBoardIDs(in: boards)), posts: posts)
    case .board(let slug):
      if let board = boards.first(where: { $0.slug == slug && $0.userReadable != false }) {
        if board.isMarket {
          marketShelf(board, posts: posts)
        } else {
          highlight(.board(board), posts: posts)
        }
      }
    }
  }

  /// A highlight section, as a placeholder while its posts load and hidden if there are none.
  @ViewBuilder
  private func highlight(_ highlight: BoardHighlight, posts: [AraPost]?) -> some View {
    if let posts {
      if !posts.isEmpty {
        HighlightSection(highlight: highlight, posts: posts) { destination = $0 }
      }
    } else {
      HighlightSection(highlight: highlight, posts: Self.placeholderPosts(count: 3)) { _ in }
        .redacted(reason: .placeholder)
        .disabled(true)
    }
  }

  @ViewBuilder
  private func marketShelf(_ board: AraBoard, posts: [AraPost]?) -> some View {
    if let posts {
      if !posts.isEmpty {
        MarketShelf(board: board, posts: posts) { destination = $0 }
      }
    } else {
      MarketShelf(board: board, posts: Self.placeholderPosts(count: 4)) { _ in }
        .redacted(reason: .placeholder)
        .disabled(true)
    }
  }

  /// Stand-ins shaped like real posts (the mocks have distinct ids).
  private static func placeholderPosts(count: Int) -> [AraPost] {
    let mocks = AraPost.mockList
    return (0..<count).map { mocks[$0 % mocks.count] }
  }

  @ViewBuilder
  var loadingView: some View {
    ForEach(viewModel.sections) { section in
      switch section {
      case .trending: highlight(.trending, posts: nil)
      case .latest: highlight(.latest(boardIDs: []), posts: nil)
      case .board(AraBoard.marketSlug): marketShelf(.mock, posts: nil)
      case .board: highlight(.board(.mock), posts: nil)
      }
    }
    ForEach(0..<5) { _ in
      ListGlassSection(header: Label(String(localized: "Notice", bundle: .module), systemImage: "bell.badge.fill")) {
        ForEach(0..<3) { _ in
          NavigationLink(destination: {
          }, label: {
            HStack {
              Text("Portal Notice", bundle: .module)
              Spacer()
              Image(systemName: "chevron.right")
                .opacity(0.3)
            }
          })
          .tint(.primary)
        }
      }
    }
  }
}

#if DEBUG
#Preview("Loading State") {
  BoardListView(PreviewBoardListViewModel(state: .loading))
}

#Preview("Loaded State") {
  BoardListView(PreviewBoardListViewModel(state: PreviewBoardListViewModel.loadedState()))
}

#Preview("Error State") {
  BoardListView(PreviewBoardListViewModel(state: .error(message: "Something went wrong")))
}
#endif
