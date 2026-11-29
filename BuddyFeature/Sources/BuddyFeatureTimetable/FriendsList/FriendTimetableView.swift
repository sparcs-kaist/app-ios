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
    .toolbarTitleDisplayMode(.inline)
    // Friends are a place of their own, not a tab: keep the tab bar out of the way.
    .toolbar(.hidden, for: .tabBar)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        favoriteButton
      }
      if !viewModel.terms.isEmpty {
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
    .alert(item: $viewModel.alertState) { state in
      Alert(
        title: Text(state.title),
        message: Text(state.message),
        dismissButton: .default(Text("OK", bundle: .module))
      )
    }
    .sheet(item: $selectedLecture) { item in
      NavigationStack {
        LectureDetailView(lecture: item.lecture, onAdd: nil, lectureClass: item.lectureClass)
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
    switch viewModel.viewState {
    case .loading:
      ProgressView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .empty:
      ContentUnavailableView {
        Label(String(localized: "No Timetable", bundle: .module), systemImage: "calendar")
      } description: {
        Text("\(viewModel.friend.name) hasn’t shared a timetable or enrolled in any lectures yet.", bundle: .module)
      }
    case .error(let message):
      ContentUnavailableView {
        Label(String(localized: "Unable to Load Timetable", bundle: .module), systemImage: "exclamationmark.triangle")
      } description: {
        Text(message)
      } actions: {
        Button(String(localized: "Try Again", bundle: .module)) {
          Task { await viewModel.load() }
        }
      }
    case .loaded(let friendTimetable):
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
      .refreshable { await viewModel.load() }
    }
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
        selectedTimetable: friendTimetable.timetable,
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
        name: viewModel.selectedTerm?.description ?? String(localized: "Semester", bundle: .module),
        isLoading: isSwitchingTerm
      )
      .animation(.spring, value: viewModel.selectedTerm)
    }
    .accessibilityLabel(Text("Semester", bundle: .module))
    .accessibilityValue(Text(viewModel.selectedTerm?.description ?? ""))
  }

  /// A semester's timetable loading after the first one showed.
  private var isSwitchingTerm: Bool {
    if viewModel.isLoadingTimetable, case .loaded = viewModel.viewState { true } else { false }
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
