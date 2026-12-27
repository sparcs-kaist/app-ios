//
//  NotificationInboxStore.swift
//  BuddyDataiOS
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import Observation
import os
import BuddyDomain

private let logger = Logger(subsystem: "org.sparcs.soap", category: "NotificationInbox")

@MainActor
@Observable
public final class NotificationInboxStore: NotificationInboxStoreProtocol {
  public private(set) var unreadCount: Int = 0

  // MARK: - Dependency
  @ObservationIgnored private let repository: NotificationInboxRepositoryProtocol?
  @ObservationIgnored private let authUseCase: AuthUseCaseProtocol?
  /// Whether Buddy is in the foreground, as it changes, starting with now.
  @ObservationIgnored private let isInForeground: @MainActor () -> AsyncStream<Bool>
  @ObservationIgnored private let removeDelivered: @Sendable () -> Void

  // MARK: - State
  @ObservationIgnored private var observationTasks: [Task<Void, Never>] = []
  @ObservationIgnored private var isAuthenticated = false
  /// Changes whenever you sign in or out, so a count fetched for a session that has ended is dropped.
  @ObservationIgnored private var session = 0
  /// Changes whenever marking notifications read starts or finishes, so a count fetched across
  /// either is dropped: the server may have counted before the read reached it.
  @ObservationIgnored private var readGeneration = 0
  /// How many marks are on their way to the server. A count isn't fetched meanwhile, as it could
  /// still include them; it is fetched once they have all arrived.
  @ObservationIgnored private var readsInFlight = 0
  @ObservationIgnored private var refreshAfterReads = false
  /// Numbers each count fetch, and the newest whose count is shown, so a fetch answered after a
  /// later one doesn't bring back the older count.
  @ObservationIgnored private var lastCountRequest = 0
  @ObservationIgnored private var shownCountRequest = 0

  // Registered from the container, which is not on the main actor.
  public nonisolated init(
    repository: NotificationInboxRepositoryProtocol?,
    authUseCase: AuthUseCaseProtocol?,
    isInForeground: @escaping @MainActor () -> AsyncStream<Bool> = TaxiUnreadStore.applicationIsInForeground,
    removeDelivered: @escaping @Sendable () -> Void = NotificationInboxStore.removeDeliveredPushes
  ) {
    self.repository = repository
    self.authUseCase = authUseCase
    self.isInForeground = isInForeground
    self.removeDelivered = removeDelivered
    Task { @MainActor [weak self] in self?.observe() }
  }

  /// Only while signed in: a request without an account is turned away and can end a sign-in
  /// under way.
  public func refresh() async {
    guard isAuthenticated, let repository else { return }
    guard readsInFlight == 0 else {
      refreshAfterReads = true
      return
    }
    let fetchedSession = session
    let fetchedGeneration = readGeneration
    lastCountRequest += 1
    let request = lastCountRequest
    let count: Int
    do {
      count = try await repository.fetchUnreadCount()
    } catch {
      logger.error("Failed to fetch unread notifications: \(error.localizedDescription, privacy: .public)")
      return
    }
    guard session == fetchedSession else { return }
    // A fetch sent later has already been answered, with a count at least as new as this one.
    guard request > shownCountRequest else { return }
    if readGeneration == fetchedGeneration {
      shownCountRequest = request
      unreadCount = count
    } else if readsInFlight > 0 {
      refreshAfterReads = true
    } else {
      // Something was marked read while this was fetched, and it has reached the server since.
      await refresh()
    }
  }

  public func markRead(id: String, wasUnread: Bool) async throws {
    guard let repository else { throw NetworkError.notFound }
    readsInFlight += 1
    readGeneration += 1
    if wasUnread { unreadCount = max(0, unreadCount - 1) }
    var failure: Error?
    do {
      try await repository.markRead(id: id)
    } catch {
      logger.error("Failed to mark a notification read: \(error.localizedDescription, privacy: .public)")
      failure = error
    }
    readsInFlight -= 1
    readGeneration += 1
    // A failed mark leaves the server's count as it was, so the lowered one is replaced with it.
    if failure != nil || refreshAfterReads {
      if readsInFlight == 0 {
        refreshAfterReads = false
        await refresh()
      } else {
        refreshAfterReads = true
      }
    }
    if let failure { throw failure }
  }

  public func markAllRead() async throws {
    guard let repository else { throw NetworkError.notFound }
    try await repository.markAllRead()
    readGeneration += 1
    unreadCount = 0
  }

  public nonisolated static func removeDeliveredPushes() {
    SystemTaxiNotifications().removeDelivered {
      guard let category = $0.request.content.userInfo["category"] as? String else { return false }
      return category.hasPrefix("feed_") || category.hasPrefix("ara_")
    }
  }

  // MARK: - Private

  private func observe() {
    observationTasks.append(Task { [weak self, authUseCase] in
      guard let authUseCase else { return }
      for await isAuthenticated in authUseCase.isAuthenticatedPublisher.values {
        guard let self else { return }
        self.authenticationChanged(to: isAuthenticated)
      }
    })

    let isInForeground = isInForeground()
    observationTasks.append(Task { [weak self] in
      for await isForeground in isInForeground where isForeground {
        guard let self else { return }
        await self.refresh()
      }
    })
  }

  private func authenticationChanged(to isAuthenticated: Bool) {
    guard isAuthenticated != self.isAuthenticated || session == 0 else { return }
    let signedOut = self.isAuthenticated && !isAuthenticated
    self.isAuthenticated = isAuthenticated
    session += 1
    // The next person to sign in mustn't see the previous account's count or notifications.
    unreadCount = 0
    if signedOut { removeDelivered() }
    if isAuthenticated {
      Task { await refresh() }
    }
  }
}
