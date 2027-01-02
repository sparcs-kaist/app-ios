//
//  SearchView.swift
//  soap
//
//  Created by Soongyu Kwon on 26/09/2025.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import BuddyFeatureTimetable
import BuddyFeaturePost
import BuddyFeatureTaxi
import FirebaseAnalytics

public struct SearchView: View {
  @State private var viewModel = SearchViewModel()
  @State private var selectedRoom: TaxiRoom? = nil
  /// A room just joined from its preview, held until the preview has closed and then the chat
  /// that opens for it.
  @State private var joinedRoom: TaxiRoom? = nil
  @State private var chatRoom: TaxiRoom? = nil
//  @State private var selectedCourse: Course? = nil
  @State private var courseSheetDetent: PresentationDetent = .height(200)
  @State private var showDepartmentPicker: Bool = false
  @FocusState private var isFocused: Bool
  @Environment(\.verticalSizeClass) private var verticalSizeClass

  /// Focuses the search field on first appearance, for when Search is pushed from a button rather
  /// than chosen as a tab. The field is then this screen's own, as the system's can't be focused before
  /// the push is over.
  private let focusesSearchFieldOnAppear: Bool
  @State private var hasFocusedSearchField = false

  public init(focusesSearchFieldOnAppear: Bool = false) {
    self.focusesSearchFieldOnAppear = focusesSearchFieldOnAppear
  }

  public var body: some View {
    // Not a group, which would start the search field afresh, and take its focus, as the content changes.
    ZStack {
      if case let .error(message) = viewModel.state {
        LoadFailedView(String(localized: "Unable to Search", bundle: .module), message: message) {
          await viewModel.scopedFetch()
        }
      } else if !viewModel.hasCriteria {
        if viewModel.searchScope == .courses {
          ContentUnavailableView(
            String(localized: "Search Courses", bundle: .module),
            systemImage: "magnifyingglass",
            description: Text("Search by name, code or professor, or browse with filters.", bundle: .module)
          )
        } else {
          ContentUnavailableView(
            String(localized: "Search Anything", bundle: .module),
            systemImage: "magnifyingglass",
            description: Text("Find courses, posts, rides and more.", bundle: .module)
          )
        }
      } else {
        resultView
      }
    }
    .navigationTitle(Text("Search", bundle: .module))
    // A large title plus the scope picker, filter bar and search field leaves
    // little of a short screen for results, so the title goes inline there.
    .toolbarTitleDisplayMode(verticalSizeClass == .compact || focusesSearchFieldOnAppear ? .inline : .inlineLarge)
    .background {
      BackgroundGradientView(color: .blue)
        .ignoresSafeArea()
    }
    .background {
      Color.systemGroupedBackground
        .ignoresSafeArea()
    }
    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
    .safeAreaBar(edge: .top) {
      VStack(spacing: 8) {
        if focusesSearchFieldOnAppear {
          SearchField(text: $viewModel.searchText, isFocused: $isFocused)
            .padding(.horizontal)
        }

        Picker(String(localized: "Search Scope", bundle: .module), selection: $viewModel.searchScope) {
          ForEach(SearchScope.allCases) { scope in
            Text(scope.description).tag(scope)
          }
        }
        .pickerStyle(.segmented)
        // A capsule to match the segmented control: the bar has no container
        // shape, so `ContainerRelativeShape` resolved to a rectangle whose
        // square corners showed past the control's rounded ends.
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal)

        // Course filters only apply in the Courses scope, so that is where they are offered.
        if viewModel.searchScope == .courses {
          CourseFilterBar(
            filter: $viewModel.courseFilter,
            period: $viewModel.coursePeriod,
            selectedDepartments: viewModel.selectedDepartments,
            onSelectDepartments: { showDepartmentPicker = true }
          )
          .transition(.opacity)
        }
      }
      .contentWidth()
      // The centred column crosses the hinge when half folded, splitting the
      // scope picker across it.
      .avoidingFold()
      .animation(.snappy, value: viewModel.searchScope)
    }
    .modifier(SystemSearchField(text: $viewModel.searchText, isEnabled: !focusesSearchFieldOnAppear))
    .onAppear {
      guard focusesSearchFieldOnAppear, !hasFocusedSearchField else { return }
      hasFocusedSearchField = true
      Task {
        // Once the screen is on its way in: bringing up the keyboard holds up the main thread, and the
        // screen would start late and skip half the way.
        try? await Task.sleep(for: .milliseconds(40))
        isFocused = true
      }
    }
    .navigationDestination(for: CourseSummary.self) { course in
      // The course page puts its professor picker in the bottom bar.
      CourseView(course: course)
        .toolbar(.hidden, for: .tabBar)
    }
    .navigationDestination(item: $chatRoom) { room in
      TaxiChatView(room: room)
    }
    .navigationDestination(for: AraPost.self) { post in
      PostView(post: post)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
          viewModel.markRead(postID: post.id)
        }
    }
    // A sheet rather than a push: the search tab only shows a search field for its root view,
    // and the department list needs its own.
    .sheet(isPresented: $showDepartmentPicker) {
      NavigationStack {
        DepartmentPicker(
          departments: viewModel.departments,
          interestedDepartmentIDs: viewModel.interestedDepartmentIDs,
          state: viewModel.departmentState,
          selection: $viewModel.courseFilter.departmentIDs,
          onRetry: { await viewModel.fetchDepartments() }
        )
        // Picks up interested departments changed in Settings since the tab first appeared.
        .task {
          await viewModel.fetchDepartments()
        }
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) {
              showDepartmentPicker = false
            }
          }
        }
      }
      .presentationDragIndicator(.visible)
      .dismissesOnDeepLink()
    }
    .task {
      await viewModel.fetchDepartments()
    }
    .analyticsScreen(name: "Search", class: String(describing: Self.self))
  }
  
  /// Takes the place of a section's results when only that section couldn't be fetched.
  private func failedNote(_ message: String) -> some View {
    LoadFailedNote(message, alignment: .center) {
      await viewModel.scopedFetch()
    }
    .frame(maxWidth: .infinity, minHeight: 100)
    .padding(.vertical, 8)
  }

  private func courseSection(courses: [CourseSummary]) -> some View {
    SearchSection(title: String(localized: "Courses", bundle: .module), searchScope: $viewModel.searchScope, targetScope: .courses) {
      if viewModel.state != .loading, viewModel.sectionErrors[.courses] != nil {
        failedNote(String(localized: "Unable to load courses.", bundle: .module))
      } else {
        SearchContent(results: courses) { course in
          NavigationLink(value: course) {
            CourseCell(course: course)
          }
          .foregroundStyle(.primary)
          .redacted(reason: viewModel.state == .loading ? .placeholder : [])
          .disabled(viewModel.state == .loading)
        } onLoadMore: {
          if viewModel.searchScope == .courses {
            await viewModel.loadCoursesNextPage()
          }
        }
      }
    }
  }
  
  private func postSection(posts: [AraPost]) -> some View {
    SearchSection(title: String(localized: "Posts", bundle: .module), searchScope: $viewModel.searchScope, targetScope: .posts) {
      if viewModel.state != .loading, viewModel.sectionErrors[.posts] != nil {
        failedNote(String(localized: "Unable to load posts.", bundle: .module))
      } else {
        SearchContent(results: posts) { post in
          NavigationLink(value: post) {
            PostListRow(post: post)
          }
          .foregroundStyle(.primary)
          .padding()
          .redacted(reason: viewModel.state == .loading ? .placeholder : [])
          .disabled(viewModel.state == .loading)
        } onLoadMore: {
          if viewModel.searchScope == .posts {
            Task {
              await viewModel.loadAraNextPage()
            }
          }
        }
      }
    }
  }
  
  private func taxiSection(rooms: [TaxiRoom]) -> some View {
    SearchSection(title: String(localized: "Rides", bundle: .module), searchScope: $viewModel.searchScope, targetScope: .taxi) {
      if viewModel.state != .loading, viewModel.sectionErrors[.taxi] != nil {
        failedNote(String(localized: "Unable to load rides.", bundle: .module))
      } else {
        SearchContent(results: rooms) { room in
          TaxiRoomCell(room: room, withOutBackground: true)
            .onTapGesture {
              selectedRoom = room
            }
            .accessibilityAddTraits(.isButton)
            .redacted(reason: viewModel.state == .loading ? .placeholder : [])
            .disabled(viewModel.state == .loading)
        }
      }
    }
    .sheet(item: $selectedRoom) {
      Task {
        await viewModel.scopedFetch()
      }
      if let joinedRoom {
        self.joinedRoom = nil
        chatRoom = joinedRoom
      }
    } content: {
      TaxiPreviewView(room: $0) { joinedRoom = $0 }
        .taxiPreviewPresentation()
        .dismissesOnDeepLink()
    }
  }
  
  private var resultView: some View {
    ScrollView {
      LazyVStack(spacing: 16) {
        if viewModel.searchScope == .all {
          courseSection(courses: viewModel.state == .loading ? Array(CourseSummary.mockList.prefix(3)) : Array(viewModel.courses.prefix(3)))
        } else if viewModel.searchScope == .courses {
          courseSection(courses: viewModel.state == .loading ? CourseSummary.mockList : viewModel.courses)
        }

        if viewModel.searchScope == .all {
          postSection(
            posts: viewModel.state == .loading ? Array(AraPost.mockList.prefix(3)) : Array(
              viewModel.posts.prefix(3)
            )
          )
        } else if viewModel.searchScope == .posts {
          postSection(posts: viewModel.state == .loading ? AraPost.mockList : viewModel.posts)
        }

        if viewModel.searchScope == .all {
          taxiSection(
            rooms: viewModel.state == .loading ? Array(TaxiRoom.mockList
              .prefix(3)) : Array(viewModel.taxiRooms
              .prefix(3))
          )
        } else if viewModel.searchScope == .taxi {
          taxiSection(rooms: viewModel.state == .loading ? TaxiRoom.mockList : viewModel.taxiRooms)
        }
      }
      .padding(.top)
      .contentWidth()
      .transition(.opacity.animation(.easeInOut(duration: 0.3)))
    }
    .scrollDismissesKeyboard(.immediately)
  }
}

private struct SystemSearchField: ViewModifier {
  @Binding var text: String
  /// Never changes while the screen is open, which would start it afresh.
  let isEnabled: Bool

  func body(content: Content) -> some View {
    if isEnabled {
      content.searchable(text: $text, prompt: Text("Search", bundle: .module))
    } else {
      content
    }
  }
}

#Preview {
  SearchView()
}
