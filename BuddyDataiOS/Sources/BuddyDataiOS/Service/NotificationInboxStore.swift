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

  // MARK: - State
  @ObservationIgnored private var observationTasks: [Task<Void, Never>] = []
  @ObservationIgnored private var isAuthenticated = false
  /// Changes whenever you sign in or out, so a count fetched for a session that has ended is dropped.
  @ObservationIgnored private var session = 0
  /// Changes whenever notifications are marked read, so a count fetched before that is dropped
  /// rather than bringing back what was just read.
  @ObservationIgnored private var readGeneration = 0

  // Registered from the container, which is not on the main actor.
  public nonisolated init(
    repository: NotificationInboxRepositoryProtocol?,
    authUseCase: AuthUseCaseProtocol?,
    isInForeground: @escaping @MainActor () -> AsyncStream<Bool> = TaxiUnreadStore.applicationIsInForeground
  ) {
    self.repository = repository
    self.authUseCase = authUseCase
    self.isInForeground = isInForeground
    Task { @MainActor [weak self] in self?.observe() }
  }

  /// Only while signed in: a request without an account is turned away and can end a sign-in
  /// under way.
  public func refresh() async {
    guard isAuthenticated, let repository else { return }
    let fetchedSession = session
    let fetchedGeneration = readGeneration
    do {
      let count = try await repository.fetchUnreadCount()
      guard session == fetchedSession, readGeneration == fetchedGeneration else { return }
      unreadCount = count
    } catch {
      logger.error("Failed to fetch unread notifications: \(error.localizedDescription, privacy: .public)")
    }
  }

  public func markRead(id: String, wasUnread: Bool) async throws {
    guard let repository else { throw NetworkError.notFound }
    readGeneration += 1
    if wasUnread { unreadCount = max(0, unreadCount - 1) }
    do {
      try await repository.markRead(id: id)
    } catch {
      logger.error("Failed to mark a notification read: \(error.localizedDescription, privacy: .public)")
      await refresh()
      throw error
    }
  }

  public func markAllRead() async throws {
    guard let repository else { throw NetworkError.notFound }
    try await repository.markAllRead()
    readGeneration += 1
    unreadCount = 0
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
    self.isAuthenticated = isAuthenticated
    session += 1
    // The next person to sign in mustn't see the previous account's count.
    unreadCount = 0
    if isAuthenticated {
      Task { await refresh() }
    }
  }
}
