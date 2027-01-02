//
//  MainView.swift
//  soap
//
//  Created by Soongyu Kwon on 12/06/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import BuddyFeatureTimetable
import BuddyFeatureFeed
import BuddyFeaturePost
import BuddyFeatureTaxi
import BuddyFeatureSearch
import BuddyFeatureMap
import BuddyFeatureShared

struct MainView: View {
  @State private var viewModel = MainViewModel()
  @State private var timetableViewModel = TimetableViewModel()
  @State private var todayLecturesAccessoryViewModel = TodayLecturesAccessoryViewModel()
  @State private var extendTimetableView: Bool = false

  @State private var selectedTab: TabSelection = .feed

  /// Search, open over the tab bar from Feed, and the screens pushed from it.
  @State private var openedSearch: OpenedSearch?
  @State private var openedSearchPath = NavigationPath()
  /// A post to open once Search has closed for it.
  @State private var feedPostIDAfterSearch: String?
  @State private var openedFeedPostID: String?
  /// The comment to show on the Feed post being opened, such as from a comment notification.
  @State private var feedCommentTarget: CommentTarget<String>?
  @State private var boardListPath = NavigationPath()
  @State private var taxiPath = NavigationPath()
  @State private var searchPath = NavigationPath()
  @State private var mapPath = NavigationPath()
  /// A place for the Map tab to open.
  @State private var mapPlaceID: String?

  @Namespace private var namespace

  /// Unread Taxi chats, for the Taxi tab's badge.

  private var feedViewModel: FeedViewModelProtocol
  private var boardListViewModel: BoardListViewModelProtocol

  init(feedViewModel: FeedViewModelProtocol = FeedViewModel(), boardListViewModel: BoardListViewModelProtocol = BoardListViewModel()) {
    self.feedViewModel = feedViewModel
    self.boardListViewModel = boardListViewModel
  }

  var body: some View {
    TabView(selection: $selectedTab) {
      Tab("Feed", systemImage: "text.rectangle.page", value: .feed) {
        NavigationStack {
          // On iPhone, Search gives its tab to Map and opens from Feed's toolbar instead.
          FeedView(
            feedViewModel,
            openedPostID: $openedFeedPostID,
            commentTarget: $feedCommentTarget,
            onSearch: isPhone ? { openedSearch = OpenedSearch() } : nil
          )
          .pushOverTabBar(item: $openedSearch, onDismiss: searchDidClose) { _ in
            PushOverTabBarStack(path: $openedSearchPath, backTitle: Text("Feed")) {
              SearchView(focusesSearchFieldOnAppear: true)
            }
          }
        }
      }

      Tab("Boards", systemImage: "tray.full", value: .board) {
        NavigationStack(path: $boardListPath) {
          BoardListView(
            boardListViewModel,
            deepLinkedPost: $viewModel.deepLinkedPost,
            commentTarget: $viewModel.araCommentTarget,
            linkAlert: viewModel.postAlertState,
            isLinkAlertPresented: $viewModel.isPostAlertPresented
          )
        }
      }

//      if UIDevice.current.userInterfaceIdiom != .phone {
        Tab("Timetable", systemImage: "square.grid.2x2", value: .timetable) {
          TimetableView(timetableViewModel)
            .environment(\.timetableSiriTipIntent, NextClassAppIntents())
        }
//      }

      if !showsProminentMapTab {
        Tab("Map", systemImage: "map", value: .map) {
          mapStack
        }
      }

      Tab("Taxi", systemImage: "car", value: .taxi) {
        NavigationStack(path: $taxiPath) {
          TaxiListView(roomToPreview: $viewModel.invitedRoom, roomToOpen: $viewModel.openedChatRoom)
        }
      }
      .badge(viewModel.taxiUnreadCount)

      if showsProminentMapTab {
        if #available(iOS 27.0, *) {
          Tab("Map", systemImage: "map", value: .map, role: .prominent) {
            mapStack
          }
        }
      }

      // iPad has room for Search as a tab; iPhone opens it from Feed.
      if !isPhone {
        Tab(value: .search, role: .search) {
          NavigationStack(path: $searchPath) {
            SearchView()
          }
        }
      }
    }
    .tabBarMinimizeBehavior(.onScrollDown)
//    .tabViewBottomAccessory(isEnabled: isTabViewAccessoryEnabled) {
//      TimelineView(.animation(minimumInterval: 1)) { context in
//        TodayLecturesAccessoryView(context: context, viewModel: todayLecturesAccessoryViewModel)
//          .matchedTransitionSource(id: "TimetableViewSource", in: namespace)
//          .onTapGesture {
//            extendTimetableView = true
//          }
//      }
//
//    }
    .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { notification in
      guard let deepLink = notification.object as? DeepLink else { return }
      _ = PendingDeepLink.take()
      handle(deepLink: deepLink)
    }
    .onAppear {
      // Raised before this view existed, e.g. by an App Intent on a cold launch, or by a link
      // opened while signed out.
      if let deepLink = PendingDeepLink.take() { handle(deepLink: deepLink) }
    }
    .alert(viewModel.alertState?.title ?? "Error", isPresented: $viewModel.isAlertPresented) {
      Button(String(localized: "Okay"), role: .cancel) { }
    } message: {
      Text(viewModel.alertState?.message ?? "Unexpected Error")
    }
    .task {
//      await todayLecturesAccessoryViewModel.setup()
      await timetableViewModel.setup()
    }
    .tabViewStyle(.tabBarOnly)
  }

  private var mapStack: some View {
    NavigationStack(path: $mapPath) {
      CampusMapView(
        placeToShow: $mapPlaceID,
        semester: timetableViewModel.selectedSemester,
        timetable: timetableViewModel.timetable
      )
    }
  }

  private var isPhone: Bool {
    UIDevice.current.userInterfaceIdiom == .phone
  }

  /// iOS 27 gives iPhone a prominent tab, set apart at the end of the bar where Search used to be.
  private var showsProminentMapTab: Bool {
    guard isPhone else { return false }
    if #available(iOS 27.0, *) { return true }
    return false
  }

  private func searchDidClose() {
    guard let id = feedPostIDAfterSearch else { return }
    feedPostIDAfterSearch = nil
    openedFeedPostID = id
  }

  private func handle(deepLink: DeepLink) {
    // What the link opens would otherwise be underneath Search.
    let isSearchOpen = openedSearch != nil
    openedSearch = nil
    feedPostIDAfterSearch = nil
    switch deepLink {
    case .taxiInvite(let code):
      // The Taxi tab presents the preview once the room arrives, as if it had been tapped there.
      selectedTab = .taxi
      taxiPath = NavigationPath()
      Task {
        await viewModel.resolveInvite(code: code)
      }
    case .taxiChat(let roomID):
      // The Taxi tab pushes the chat once the room arrives, as if it had been chosen from Chats.
      selectedTab = .taxi
      taxiPath = NavigationPath()
      Task {
        await viewModel.resolveTaxiChat(roomID: roomID)
      }
    case .araPost(let id, let commentID):
      selectedTab = .board
      Task {
        await viewModel.resolvePost(id: id, commentID: commentID)
      }
    case .feedPost(let id, let commentID):
      // Opened as if chosen from the Feed, such as from a comment notification.
      selectedTab = .feed
      feedCommentTarget = CommentTarget(postID: id, commentID: commentID)
      if isSearchOpen {
        // Only one screen at a time can be over the tab bar.
        feedPostIDAfterSearch = id
      } else {
        openedFeedPostID = id
      }
    case .timetable:
      selectedTab = .timetable
    case .campusPlace(let id):
      // The Map tab opens it once its places are here, as if its marker had been tapped.
      selectedTab = .map
      mapPath = NavigationPath()
      mapPlaceID = id
    }
  }



  private var isTabViewAccessoryEnabled: Bool {
    switch selectedTab {
    case .feed:
      return openedSearch == nil && openedFeedPostID == nil
    case .board:
      return boardListPath.isEmpty
    case .taxi:
      return taxiPath.isEmpty
    case .search:
      return searchPath.isEmpty
    case .map:
      return true
    default:
      return false
    }
  }
}

/// Search, as opened from Feed's toolbar.
private struct OpenedSearch: Identifiable {
  var id: String { "search" }
}

//#Preview {
//  MainView(feedViewModel: MockFeedViewModel(), boardListViewModel: MockBoardListViewModel())
//}
