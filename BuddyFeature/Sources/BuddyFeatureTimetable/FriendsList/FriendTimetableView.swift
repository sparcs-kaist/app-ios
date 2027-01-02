//
//  FriendTimetableView.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 28/09/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import TimetableUI

/// A friend's timetable for one semester at a time: the one they share, or their enrolled
/// lectures when they share none. Read-only; tapping a lecture shows its details.
struct FriendTimetableView: View {
  @State private var viewModel: FriendTimetableViewModel
  @State private var selectedLecture: LectureItem?
  /// The active fold as column geometry, so the two columns meet in the crease.
  @State private var foldSplit: FoldSplit?

  /// Keeps the grid usable on short (landscape) screens, as the main timetable does.
  private static let minimumGridHeight: CGFloat = 500

  init(friend: Friend, term: FriendTimetableTerm? = nil) {
    self._viewModel = State(initialValue: FriendTimetableViewModel(friend: friend, term: term))
  }

  var body: some View {
    GeometryReader { reader in
      content(
        gridHeight: max(reader.size.height * 0.8, Self.minimumGridHeight),
        isWide: reader.size.width > LayoutMetrics.twoColumnWidthThreshold
      )
    }
    .background(Color.systemGroupedBackground)
    .navigationTitle(viewModel.friend.name)
    .navigationSubtitle(inClassStatus)
    .toolbarTitleDisplayMode(.inline)
    // Friends are a place of their own, not a tab: keep the tab bar out of the way.
    .toolbar(.hidden, for: .tabBar)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        favoriteButton
      }
      // Up from the start, loading, so it doesn't pop in beside the star once semesters arrive.
      if showsSemesterMenu {
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        if #available(iOS 27.1, *) {
          // The menu names the semester, which a vertical bar (iPhone Duo) has no
          // room for: it stays across the top while Back and the star keep to
          // the side bar, as Timetable Sharing's selector does.
          ToolbarItem(placement: .topBarTrailing) {
            semesterMenu
          }
          .axisBehavior(.horizontalOnly)
        } else {
          ToolbarItem(placement: .topBarTrailing) {
            semesterMenu
          }
        }
      }
    }
    .task { await viewModel.load() }
    .failureAlert(viewModel.alertState, isPresented: $viewModel.isAlertPresented)
    .sheet(item: $selectedLecture) { item in
      NavigationStack {
        LectureDetailView(
          lecture: item.lecture,
          onAdd: nil,
          lectureClass: item.lectureClass,
          syllabusURL: shownTerm.flatMap { item.lecture.syllabusURL(year: $0.year, semester: $0.semester) }
        )
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
                selectedLecture = nil
              }
            }
          }
      }
      .presentationDragIndicator(.visible)
      .presentationDetents([.medium, .large])
      .trailingPresentationPlacement()
    }
  }

  /// The semester of the timetable on screen, which the menu is ahead of while another loads.
  private var shownTerm: FriendTimetableTerm? {
    guard case .loaded(let friendTimetable) = viewModel.state else { return nil }
    return friendTimetable.term
  }

  /// Whether the friend is in class, as their row in the friends list says, kept current by
  /// pulling to refresh. Nothing between semesters, when the server can't tell.
  private var inClassStatus: String {
    switch viewModel.hasScheduleNow {
    case true?: String(localized: "In class now", bundle: .module)
    case false?: String(localized: "Not in class", bundle: .module)
    case nil: ""
    }
  }

  /// A yellow star while the friend is a favourite, as in the friends list.
  private var favoriteButton: some View {
    Button {
      Task { await viewModel.toggleFavorite() }
    } label: {
      if viewModel.isFavorite {
        Label {
          Text("Unfavorite", bundle: .module)
        } icon: {
          Image(systemName: "star.fill")
        }
      } else {
        Label {
          Text("Favorite", bundle: .module)
        } icon: {
          Image(systemName: "star")
        }
      }
    }
    .contentTransition(.symbolEffect(.replace))
    .tint(viewModel.isFavorite ? .yellow : nil)
    .disabled(viewModel.isSavingFavorite)
  }

  @ViewBuilder
  private func content(gridHeight: CGFloat, isWide: Bool) -> some View {
    switch viewModel.state {
    case .loading:
      // The loaded layout with placeholder lectures, so the grid and list don't pop in.
      timetableLayout(Self.placeholder, gridHeight: gridHeight, isWide: isWide)
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .scrollDisabled(true)
    case .empty:
      ContentUnavailableView {
        Label(String(localized: "No Timetable", bundle: .module), systemImage: "calendar")
      } description: {
        Text("\(viewModel.friend.name) hasn’t shared a timetable or enrolled in any lectures yet.", bundle: .module)
      }
    case .error(let message):
      LoadFailedView(String(localized: "Unable to Load Timetable", bundle: .module), message: message) {
        await viewModel.load()
      }
    case .loaded(let friendTimetable):
      timetableLayout(friendTimetable, gridHeight: gridHeight, isWide: isWide)
        .refreshable { await viewModel.refresh() }
    }
  }

  /// Stands in for the friend's timetable while it loads.
  private static let placeholder = FriendTimetable(
    term: FriendTimetableTerm(year: Calendar.current.component(.year, from: .now), semester: .autumn),
    source: .enrolment,
    timetable: Timetable(id: "placeholder", lectures: Array(Lecture.mockList.prefix(4)))
  )

  private func timetableLayout(_ friendTimetable: FriendTimetable, gridHeight: CGFloat, isWide: Bool) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        header(friendTimetable)

        if isWide {
          // As the timetable tab lays out a wide screen: the grid on the left, its lectures
          // on the right. Half-folded, the gutter widens to the fold band and the grid takes
          // the leading half, so neither is cut in two by the crease.
          HStack(alignment: .top, spacing: foldSplit?.gutter ?? 28) {
            grid(friendTimetable, height: gridHeight)
              .frame(minWidth: foldSplit?.leadingWidth, maxWidth: foldSplit?.leadingWidth ?? .infinity)
            lectureList(friendTimetable)
              .frame(maxWidth: .infinity)
          }
          .foldSplit($foldSplit)
          .animation(.snappy, value: foldSplit)
        } else {
          grid(friendTimetable, height: gridHeight)
          lectureList(friendTimetable)
        }
      }
      .padding()
      // Crossfade from one semester's table to the next.
      .animation(.spring, value: friendTimetable)
    }
    // One readable column when narrow; two when wide take the whole width, as the timetable
    // tab does. Either way the scroll bar runs along the screen's edge.
    .scrollContentWidth(isEnabled: !isWide, indicatorsAtScreenEdge: true)
  }

  private func header(_ friendTimetable: FriendTimetable) -> some View {
    HStack {
      sourceLabel(friendTimetable)
      Spacer()
      if !viewModel.sharedLectureIDs.isEmpty {
        Label {
          Text("\(viewModel.sharedLectureIDs.count) Shared", bundle: .module)
        } icon: {
          Image(systemName: "person.2.fill")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
      }
    }
  }

  private func grid(_ friendTimetable: FriendTimetable, height: CGFloat) -> some View {
    ThemedGridCard {
      TimetableGrid(
        // An empty grid while loading: placeholder lectures would read as real classes.
        selectedTimetable: friendTimetable == Self.placeholder
          ? Timetable(id: "placeholder", lectures: [])
          : friendTimetable.timetable,
        sharedLectureIDs: viewModel.sharedLectureIDs,
        selectedLecture: { showLecture($0) },
        placement: .view
      )
    }
    .frame(height: height)
  }

  private func lectureList(_ friendTimetable: FriendTimetable) -> some View {
    LectureList(
      lectures: friendTimetable.timetable.lectures,
      activities: friendTimetable.timetable.activities,
      selectedLecture: { showLecture($0) },
      sharedLectureIDs: viewModel.sharedLectureIDs
    )
    .timetableCardStyle()
  }

  /// Says whether this is a timetable the friend chose to share or their enrolled lectures.
  private func sourceLabel(_ friendTimetable: FriendTimetable) -> some View {
    Group {
      switch friendTimetable.source {
      case .shared(let name):
        Label(name.isEmpty ? String(localized: "Shared Timetable", bundle: .module) : name, systemImage: "person.2")
      case .enrolment:
        Label(String(localized: "Academic Timetable", bundle: .module), systemImage: "graduationcap")
      }
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
  }

  private var semesterMenu: some View {
    Menu {
      Picker(
        String(localized: "Semester", bundle: .module),
        selection: Binding(
          get: { viewModel.selectedTerm },
          set: { term in
            guard let term else { return }
            Task { await viewModel.select(term) }
          }
        )
      ) {
        ForEach(viewModel.terms) { term in
          Text(term.description).tag(Optional(term))
        }
      }
    } label: {
      SelectorLabel(
        // A semester's worth of width before any is known, so the title beside it doesn't
        // shift when the real one arrives.
        name: (viewModel.selectedTerm ?? Self.placeholder.term).description,
        isLoading: isLoadingTerm,
        isPlaceholder: viewModel.selectedTerm == nil,
        reservingWidthFor: reservedTermNames
      )
      .animation(.spring, value: viewModel.selectedTerm)
    }
    // Nothing to pick until the semesters arrive.
    .disabled(viewModel.terms.isEmpty)
    .accessibilityLabel(Text("Semester", bundle: .module))
    .accessibilityValue(Text(viewModel.selectedTerm?.description ?? ""))
  }

  /// While loading, before the semesters are known, and whenever there are some to pick from.
  /// Every semester of the placeholder's year and the friend's years: the selector is as
  /// wide as the widest, loading or not, so the title beside it stays put.
  private var reservedTermNames: [String] {
    let years = Set([Self.placeholder.term.year] + viewModel.terms.map(\.year))
    let names = years.flatMap { year in
      [SemesterType.spring, .summer, .autumn, .winter].map {
        FriendTimetableTerm(year: year, semester: $0).description
      }
    }
    return Array(Set(names)).sorted()
  }

  private var showsSemesterMenu: Bool {
    !viewModel.terms.isEmpty || viewModel.state == .loading
  }

  /// The semesters, or a semester's timetable, loading.
  private var isLoadingTerm: Bool {
    viewModel.isLoadingTimetable || viewModel.state == .loading
  }

  private func showLecture(_ item: LectureItem) {
    viewModel.lectureOpened()
    selectedLecture = item
  }
}

#Preview {
  NavigationStack {
    FriendTimetableView(friend: .mock)
  }
}
