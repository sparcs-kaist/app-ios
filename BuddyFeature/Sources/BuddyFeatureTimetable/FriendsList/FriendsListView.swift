//
//  FriendsListView.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 9/26/26.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import FirebaseAnalytics
import TipKit

struct FriendsListView: View {
  @State private var viewModel = FriendsListViewModel()

  @State private var showAddFriendsSheet = false
  @State private var showSharingSheet = false
  /// The friend Delete was chosen for, until it's confirmed.
  @State private var friendToDelete: Friend?
  @State private var searchText = ""
  @Environment(\.dismiss) private var dismiss

  @Namespace private var sheetTransition
  /// Each friend's row, which their timetable zooms out of.
  @Namespace private var friendTransition

  /// A group of one, for its observable `currentTip`: the tip's section goes once it's dismissed.
  @State private var tips = TipGroup { SwipeFriendTip() }

  var body: some View {
    content
      .navigationTitle(Text("Friends", bundle: .module))
      .toolbarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Back", bundle: .module), systemImage: "chevron.backward") {
            dismiss()
          }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            showAddFriendsSheet = true
          } label: {
            Label {
              Text("Add Friend", bundle: .module)
            } icon: {
              Image(systemName: "person.badge.plus")
            }
          }
        }
        .matchedTransitionSource(id: "addFriends", in: sheetTransition)
      }
      .navigationDestination(for: Friend.self) { friend in
        FriendTimetableView(friend: friend)
          .navigationTransition(.zoom(sourceID: friend.id, in: friendTransition))
      }
      .sheet(isPresented: $showSharingSheet) {
        TimetableSharingView()
          .dismissesOnDeepLink()
          .navigationTransition(.zoom(sourceID: "sharing", in: sheetTransition))
      }
      .sheet(isPresented: $showAddFriendsSheet) {
        AddFriendsView(viewModel: viewModel)
          .dismissesOnDeepLink()
          .navigationTransition(.zoom(sourceID: "addFriends", in: sheetTransition))
      }
      .failureAlert(viewModel.alertState, isPresented: $viewModel.isAlertPresented)
      .task {
        await viewModel.load()
        await viewModel.loadMyCode()
      }
      .analyticsScreen(name: "Friends", class: String(describing: Self.self))
  }

  @ViewBuilder
  private var content: some View {
    // Loading and loaded are one list, so the navigation bar keeps its search field from the
    // start instead of setting it up again when friends arrive.
    if let friends = listedFriends {
      friendsList(friends)
    } else if case .error(let message) = viewModel.state {
      LoadFailedView(String(localized: "Couldn’t Load Friends", bundle: .module), message: message) {
        await viewModel.load()
      }
    } else {
      ContentUnavailableView {
        Label {
          Text("No Friends Yet", bundle: .module)
        } icon: {
          Image(systemName: "person.2")
        }
      } description: {
        Text("Add a friend with their code to see them here.", bundle: .module)
      } actions: {
        Button {
          showAddFriendsSheet = true
        } label: {
          Text("Add Friend", bundle: .module)
        }
        .buttonStyle(.borderedProminent)

        Button {
          showSharingSheet = true
        } label: {
          Text("Choose What Friends See", bundle: .module)
        }
        .matchedTransitionSource(id: "sharing", in: sheetTransition)
      }
    }
  }

  /// The friends to list: placeholders while loading, nil when there's no list to show.
  private var listedFriends: [Friend]? {
    switch viewModel.state {
    case .loading: Self.placeholderFriends
    case .loaded(let friends): friends
    case .empty, .error: nil
    }
  }

  private var isLoading: Bool {
    viewModel.state == .loading
  }

  private func friendsList(_ friends: [Friend]) -> some View {
    let matches = isLoading ? friends : matching(friends)
    let favorites = matches.filter(\.isFavorite)
    let others = matches.filter { !$0.isFavorite }
    return List {
      // Not while searching, when the rows below are what matters.
      if searchText.isEmpty || isLoading {
        Section {
          sharingRow
        }
        if !isLoading, let tip = tips.currentTip {
          Section {
            TipView(tip)
              .tipBackground(Color.clear)
          }
        }
      }
      if isLoading {
        // The list's own shape with placeholder rows, so nothing jumps when friends arrive.
        Section {
          ForEach(friends) { friend in
            FriendRow(friend: friend)
          }
          .redacted(reason: .placeholder)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        }
      } else {
        if !favorites.isEmpty {
          Section {
            rows(favorites)
          } header: {
            Text("Favorites", bundle: .module)
          }
        }
        if !others.isEmpty {
          Section {
            rows(others)
          } header: {
            // A lone section needs no heading.
            if !favorites.isEmpty {
              Text("Friends", bundle: .module)
            }
          }
        }
      }
    }
    // Rows at a readable width on the inner display, as other scrolling screens are, with the
    // scroll bar along the screen's edge.
    .scrollContentWidth(indicatorsAtScreenEdge: true)
    .overlay {
      if matches.isEmpty {
        ContentUnavailableView.search(text: searchText)
      }
    }
    // Always shown: the list is there from the push on, and an automatic search field would
    // start tucked away above it.
    .searchable(
      text: $searchText,
      placement: .navigationBarDrawer(displayMode: .always),
      prompt: Text("Search Friends", bundle: .module)
    )
    .refreshable {
      await viewModel.refresh()
    }
  }

  /// Plain rows: no favourite star or in-class dot to tint the skeleton.
  private static let placeholderFriends = Friend.mockList.map {
    Friend(id: $0.id, name: $0.name, isFavorite: false, hasScheduleNow: false)
  }

  /// What friends see of your timetables, above the friends themselves.
  private var sharingRow: some View {
    Button {
      showSharingSheet = true
    } label: {
      HStack(spacing: 12) {
        Image(systemName: "calendar.and.person")
          .font(.title3)
          .foregroundStyle(.white)
          .frame(width: 44, height: 44)
          .background(.tint, in: .circle)

        VStack(alignment: .leading, spacing: 2) {
          Text("Choose What Friends See", bundle: .module)
            .font(.body)
            .foregroundStyle(.primary)
          Text("Set the timetable you share for each semester.", bundle: .module)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }

        Spacer()

        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.tertiary)
      }
      .padding(.vertical, 2)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .matchedTransitionSource(id: "sharing", in: sheetTransition)
  }

  private func matching(_ friends: [Friend]) -> [Friend] {
    let query = searchText.trimmingCharacters(in: .whitespaces)
    guard !query.isEmpty else { return friends }
    return friends.filter { $0.name.localizedStandardContains(query) }
  }

  private func rows(_ friends: [Friend]) -> some View {
    ForEach(friends) { friend in
      NavigationLink(value: friend) {
        FriendRow(friend: friend)
      }
      .matchedTransitionSource(id: friend.id, in: friendTransition)
      .confirmationDialog(
        String(localized: "Delete \(friend.name)?", bundle: .module),
        isPresented: Binding {
          friendToDelete?.id == friend.id
        } set: { isPresented in
          if !isPresented { friendToDelete = nil }
        },
        titleVisibility: .visible
      ) {
        Button(String(localized: "Delete", bundle: .module), role: .destructive) {
          Task { await viewModel.delete(friend) }
        }
        Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
      } message: {
        Text("You can add them again with their code.", bundle: .module)
      }
      .swipeActions(edge: .leading, allowsFullSwipe: true) {
        Button {
          SwipeFriendTip().invalidate(reason: .actionPerformed)
          Task { await viewModel.toggleFavorite(friend) }
        } label: {
          if friend.isFavorite {
            Label {
              Text("Unfavorite", bundle: .module)
            } icon: {
              Image(systemName: "star.slash")
            }
          } else {
            Label {
              Text("Favorite", bundle: .module)
            } icon: {
              Image(systemName: "star")
            }
          }
        }
        .tint(.yellow)
      }
      .swipeActions(edge: .trailing, allowsFullSwipe: true) {
        // Not a destructive role, which would take the row away before the question is answered.
        Button {
          SwipeFriendTip().invalidate(reason: .actionPerformed)
          friendToDelete = friend
        } label: {
          Label {
            Text("Delete", bundle: .module)
          } icon: {
            Image(systemName: "trash")
          }
        }
        .tint(.red)
      }
      .contextMenu {
        Button {
          SwipeFriendTip().invalidate(reason: .actionPerformed)
          Task { await viewModel.toggleFavorite(friend) }
        } label: {
          if friend.isFavorite {
            Label {
              Text("Unfavorite", bundle: .module)
            } icon: {
              Image(systemName: "star.slash")
            }
          } else {
            Label {
              Text("Favorite", bundle: .module)
            } icon: {
              Image(systemName: "star")
            }
          }
        }
        Button(role: .destructive) {
          SwipeFriendTip().invalidate(reason: .actionPerformed)
          friendToDelete = friend
        } label: {
          Label {
            Text("Delete", bundle: .module)
          } icon: {
            Image(systemName: "trash")
          }
        }
      }
    }
  }
}

private struct FriendRow: View {
  let friend: Friend

  var body: some View {
    HStack(spacing: 12) {
      InitialsCircle(name: friend.name, diameter: 44)
        .overlay(alignment: .bottomTrailing) {
          if friend.hasScheduleNow == true {
            Circle()
              .fill(.green)
              .frame(width: 13, height: 13)
              .overlay(Circle().stroke(Color.secondarySystemGroupedBackground, lineWidth: 2))
          }
        }

      VStack(alignment: .leading, spacing: 2) {
        Text(friend.name)
          .font(.body)
          .foregroundStyle(.primary)

        // Nothing between semesters, when the server can't tell.
        if let inClass = friend.hasScheduleNow {
          Group {
            if inClass {
              Text("In class now", bundle: .module)
            } else {
              Text("Not in class", bundle: .module)
            }
          }
          .font(.subheadline)
          .foregroundStyle(inClass ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
        }
      }

      Spacer()

      if friend.isFavorite {
        Image(systemName: "star.fill")
          .font(.footnote)
          .foregroundStyle(.yellow)
          .accessibilityLabel(Text("Favorite", bundle: .module))
      }
    }
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }
}

#Preview {
  NavigationStack {
    FriendsListView()
  }
}
