//
//  FriendsListViewModel.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 28/09/2026.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain

@MainActor
@Observable
final class FriendsListViewModel: ContentLoading {
  // MARK: - State
  var state: FriendsListViewState = .loading

  /// The user's own invite code, or `nil` while loading / when the endpoint is
  /// unavailable (it 404s on production for now).
  var myCode: String?
  var isMyCodeUnavailable: Bool = false
  private(set) var isResettingCode = false
  /// Shown by the Add Friends sheet, which is in front when a reset fails.
  var codeResetError: AlertState?
  /// Why a code wasn't added; shown by the Add Friends sheet, which stays open for another try.
  var addFriendError: AlertState?

  var alertState: AlertState?
  var isAlertPresented = false

  var hasContent: Bool {
    if case .loaded = state { true } else { false }
  }

  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.friendUseCase) private var friendUseCase: FriendUseCaseProtocol?
  @ObservationIgnored @Injected(\.crashlyticsService) private var crashlyticsService: CrashlyticsServiceProtocol?
  @ObservationIgnored @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  /// Bumped by every load, so only the newest one shows: an older one, such as a refresh
  /// that began before a delete, could otherwise answer last with the list from before.
  @ObservationIgnored private var loadGeneration = 0

  // MARK: - Loading
  /// Loads the friends, quietly keeping the ones shown if that fails.
  func load() async {
    await load(alerts: false)
  }

  /// Loads the friends again because you asked, and says so if that fails.
  func refresh() async {
    await load(alerts: true)
  }

  private func load(alerts: Bool) async {
    guard let friendUseCase else { return }
    loadGeneration += 1
    let request = loadGeneration
    await load(
      failureTitle: String(localized: "Couldn’t Load Friends", bundle: .module),
      alerts: alerts,
      retry: { [weak self] in await self?.refresh() }
    ) {
      do {
        let list = try await friendUseCase.fetchFriends()
        guard request == loadGeneration else { return }
        apply(friends: list.friends)
        analyticsService?.logEvent(FriendsListViewEvent.friendsLoaded)
      } catch {
        guard request == loadGeneration else { return }
        crashlyticsService?.recordException(error: error)
        throw error
      }
    }
  }

  func loadMyCode() async {
    guard let friendUseCase else { return }
    do {
      myCode = try await friendUseCase.fetchMyCode()
      isMyCodeUnavailable = false
    } catch {
      // The code endpoint is not yet available everywhere; fail quietly and let
      // the view fall back rather than surfacing an alert.
      crashlyticsService?.recordException(error: error)
      myCode = nil
      isMyCodeUnavailable = true
    }
  }

  /// Replaces the user's code with a new one. The old code stops working; friends stay.
  /// - Returns: Whether the code changed.
  func resetMyCode() async -> Bool {
    guard let friendUseCase, !isResettingCode else { return false }
    isResettingCode = true
    defer { isResettingCode = false }
    do {
      myCode = try await friendUseCase.regenerateMyCode()
      isMyCodeUnavailable = false
      analyticsService?.logEvent(FriendsListViewEvent.codeReset)
      return true
    } catch {
      crashlyticsService?.recordException(error: error)
      codeResetError = AlertState(
        title: String(localized: "Couldn’t Reset Code", bundle: .module),
        message: error.localizedDescription
      )
      // The reset may have gone through with only its answer lost: show what the server holds.
      await loadMyCode()
      return false
    }
  }

  // MARK: - Mutations
  /// - Returns: Whether the friend was added.
  func addFriend(code: String) async -> Bool {
    guard let friendUseCase, let normalized = FriendCode.normalized(code) else { return false }
    do {
      try await friendUseCase.addFriend(code: normalized)
      analyticsService?.logEvent(FriendsListViewEvent.friendAdded)
      await load()
      return true
    } catch let error as AddFriendError {
      addFriendError = AlertState(
        title: String(localized: "Couldn’t Add Friend", bundle: .module),
        message: error.localizedDescription
      )
      return false
    } catch {
      crashlyticsService?.recordException(error: error)
      addFriendError = AlertState(
        title: String(localized: "Something Went Wrong", bundle: .module),
        message: error.localizedDescription
      )
      return false
    }
  }

  func delete(_ friend: Friend) async {
    guard let friendUseCase else { return }
    do {
      try await friendUseCase.deleteFriend(id: friend.id)
      analyticsService?.logEvent(FriendsListViewEvent.friendDeleted)
      // In case the list can't be loaded again, which leaves this one on screen.
      if case .loaded(let friends) = state {
        apply(friends: friends.filter { $0.id != friend.id })
      }
      await load()
    } catch {
      crashlyticsService?.recordException(error: error)
      presentError(error)
    }
  }

  func toggleFavorite(_ friend: Friend) async {
    guard let friendUseCase else { return }
    do {
      try await friendUseCase.setFavorite(id: friend.id, isFavorite: !friend.isFavorite)
      analyticsService?.logEvent(FriendsListViewEvent.favoriteToggled)
      // As after a delete.
      if case .loaded(let friends) = state {
        apply(friends: friends.map {
          guard $0.id == friend.id else { return $0 }
          return Friend(id: $0.id, name: $0.name, isFavorite: !friend.isFavorite, hasScheduleNow: $0.hasScheduleNow)
        })
      }
      await load()
    } catch {
      crashlyticsService?.recordException(error: error)
      presentError(error)
    }
  }

  // MARK: - Helpers

  /// Favourites float to the top, then everyone is ordered by name so the list
  /// stays stable across reloads.
  private func apply(friends: [Friend]) {
    guard !friends.isEmpty else {
      state = .empty
      return
    }
    let sorted = friends.sorted { lhs, rhs in
      if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite }
      return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
    state = .loaded(friends: sorted)
  }

  private func presentError(_ error: Error) {
    alertState = AlertState(
      title: String(localized: "Something Went Wrong", bundle: .module),
      message: error.localizedDescription
    )
    isAlertPresented = true
  }
}
