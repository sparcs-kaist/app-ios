//
//  AuthUseCase.swift
//  soap
//
//  Created by Soongyu Kwon on 09/07/2025.
//

import UIKit
import Combine
import os
import BuddyDomain
import BuddyDataCore
import Factory
import WidgetKit

private let logger = Logger(subsystem: "org.sparcs.soap", category: "Auth")

public actor AuthUseCase: AuthUseCaseProtocol {
  private let authenticationService: AuthenticationServiceProtocol
  private let tokenStorage: TokenStorageProtocol
  private let araUserRepository: AraUserRepositoryProtocol?
  private let otlUserRepository: OTLUserRepositoryProtocol?
  private let taxiUserRepository: TaxiUserRepositoryProtocol?
  private let fcmUseCase: FCMUseCaseProtocol?

  // `CurrentValueSubject` is internally thread-safe, so it is marked
  // `nonisolated(unsafe)` to let the auth-state publisher be read and observed
  // from any isolation domain.
  private nonisolated(unsafe) let _isAuthenticatedSubject = CurrentValueSubject<Bool, Never>(false)
  public nonisolated var isAuthenticatedPublisher: AnyPublisher<Bool, Never> {
    _isAuthenticatedSubject.eraseToAnyPublisher()
  }
  public nonisolated var isAuthenticated: Bool {
    _isAuthenticatedSubject.value
  }

  // In-flight refresh coordination. Because the check-and-assign of
  // `refreshTask` in `refreshAccessToken(force:)` runs without an intervening
  // `await`, actor isolation guarantees only one refresh task is ever created —
  // replacing the previous `Mutex`.
  private var refreshTask: Task<Void, Error>?
  private var isSigningOut = false
  private var lastFailure: Date?
  private let refreshCooldown: TimeInterval = 10

  // A `Timer` needs a run loop, so it is confined to the MainActor.
  @MainActor private var refreshTimer: Timer?

  // Called after a successful token refresh. Assigned once at registration
  // time, so `nonisolated(unsafe)` permits the synchronous assignment.
  public nonisolated(unsafe) var onTokenRefresh: (() -> Void)?

  // Foreground observer, set once in `init` and removed in `deinit`.
  private nonisolated(unsafe) var foregroundObserver: (any NSObjectProtocol)?

  public init(
    authenticationService: AuthenticationServiceProtocol,
    tokenStorage: TokenStorageProtocol,
    araUserRepository: AraUserRepositoryProtocol?,
    otlUserRepository: OTLUserRepositoryProtocol?,
    taxiUserRepository: TaxiUserRepositoryProtocol?,
    fcmUseCase: FCMUseCaseProtocol? = nil
  ) {
    self.fcmUseCase = fcmUseCase
    self.authenticationService = authenticationService
    self.tokenStorage = tokenStorage
    self.araUserRepository = araUserRepository
    self.otlUserRepository = otlUserRepository
    self.taxiUserRepository = taxiUserRepository

    let hasValidAccessToken = tokenStorage.getAccessToken() != nil && !tokenStorage.isTokenExpired()
    let hasRefreshToken = tokenStorage.getRefreshToken() != nil
    _isAuthenticatedSubject.value = hasValidAccessToken || hasRefreshToken
    scheduleRefreshTimer()
    observeForeground()
  }

  deinit {
    if let foregroundObserver {
      NotificationCenter.default.removeObserver(foregroundObserver)
    }
  }

  // MARK: - Foreground Refresh
  private nonisolated func observeForeground() {
    foregroundObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { [weak self] in
        // Re-check storage after activation, including a launch while the
        // keychain was locked. A failed read must not leave the app signed out.
        try? await self?.refreshAccessToken(force: false)
      }
    }
  }

  // MARK: - Timer Scheduling
  private nonisolated func scheduleRefreshTimer() {
    // Timers must be scheduled on a run loop, so hop to the MainActor.
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.refreshTimer?.invalidate()
      guard let expirationDate = self.tokenStorage.getTokenExpirationDate() else { return }
      let buffer: TimeInterval = 5 * 60 // 5 min
      let fireDate = expirationDate.addingTimeInterval(-buffer)
      let interval = max(fireDate.timeIntervalSinceNow, 0)
      guard interval > 0 else { return }
      self.refreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
        Task { [weak self] in
          try? await self?.refreshAccessToken(force: false)
        }
      }
    }
  }

  private nonisolated func cancelRefreshTimer() {
    Task { @MainActor [weak self] in
      self?.refreshTimer?.invalidate()
      self?.refreshTimer = nil
    }
  }

  // MARK: - Access Token
  public nonisolated func getAccessToken() -> String? {
    if tokenStorage.isTokenExpired() {
      logger.debug("Access token is expired; returning nil. Caller should use getValidAccessToken() to refresh.")
      // If the token is expired, return nil. Caller should invoke getValidAccessToken() to attempt refresh asynchronously.
      return nil
    }
    return tokenStorage.getAccessToken()
  }

  public func getValidAccessToken() async throws -> String {
    if tokenStorage.getAccessToken() == nil || tokenStorage.isTokenExpired() {
      logger.debug("Access token is expired. Refreshing...")
      try await refreshAccessToken(force: false)
    }

    guard let accessToken = tokenStorage.getAccessToken() else {
      throw AuthUseCaseError.noAccessToken
    }

    return accessToken
  }

  public func refreshAccessToken(force: Bool) async throws {
    guard !isSigningOut else { throw NetworkError.unauthorized }

    // Coalesce concurrent callers onto the in-flight refresh, if any.
    if let refreshTask {
      try await refreshTask.value
      return
    }

    if tokenStorage.getAccessToken() != nil, !tokenStorage.isTokenExpired(), !force {
      _isAuthenticatedSubject.value = true
      scheduleRefreshTimer()
      return
    }

    if let lastFailure,
       Date().timeIntervalSince(lastFailure) < refreshCooldown {
      throw AuthUseCaseError.refreshFailed(
        NSError(domain: "AuthUseCase", code: -1, userInfo: [NSLocalizedDescriptionKey: "Refresh on cooldown"])
      )
    }

    // No `await` between the nil-check above and this assignment, so actor
    // isolation guarantees a single task is created for concurrent callers.
    let task = Task { [weak self] () throws -> Void in
      guard let self else { return }
      try await self.performTokenRefresh()
    }
    refreshTask = task
    defer { refreshTask = nil }

    try await task.value
  }

  private func performTokenRefresh() async throws {
    // Read errors (including a locked keychain) preserve the session. Only a
    // successful read confirming that the token is absent can clear it.
    guard let currentRefreshToken = try tokenStorage.readRefreshToken() else {
      tokenStorage.clearTokens()
      _isAuthenticatedSubject.value = false
      cancelRefreshTimer()
      clearSessionData()
      WidgetCenter.shared.reloadAllTimelines()
      throw AuthUseCaseError.refreshFailed(NSError(domain: "AuthUseCase", code: 401, userInfo: [NSLocalizedDescriptionKey: "No refresh token available"]))
    }

    do {
      let authenticationService = self.authenticationService
      let tokenStorage = self.tokenStorage
      // Mark the in-flight refresh on the task-local
      try await AuthRetryConfig.$isRefreshing.withValue(true) {
        try await AuthTokenRefreshCoordinator.shared.refresh(
          refreshToken: currentRefreshToken,
          tokenStorage: tokenStorage
        ) {
          try await authenticationService.refreshAccessToken(
            refreshToken: currentRefreshToken
          )
        }
      }
      _isAuthenticatedSubject.value = true
      lastFailure = nil
      logger.info("Successfully refreshed access token.")
      scheduleRefreshTimer() // set timer on success
      onTokenRefresh?()
    } catch {
      logger.error("Token refresh failed: \(error.localizedDescription, privacy: .public)")
      lastFailure = Date()
      // Only clear tokens on auth error (401), not on network/decoding errors
      let isAuthError: Bool
      if let networkError = error as? NetworkError, case .unauthorized = networkError {
        isAuthError = true
      } else {
        isAuthError = false
      }
      if isAuthError {
        tokenStorage.clearTokens()
        _isAuthenticatedSubject.value = false
        cancelRefreshTimer()
        // The session is gone, so the Credits widgets mustn't keep showing the GPA, nor the
        // Taxi tab where this account travels.
        clearSessionData()
        WidgetCenter.shared.reloadAllTimelines()
      }
      throw AuthUseCaseError.refreshFailed(error)
    }
  }

  public func signIn() async throws {
    guard let araUserRepository, let otlUserRepository, let taxiUserRepository else { return }
    // Tracks which service is being contacted so a failure can tell the user which one broke.
    var step: SignInStep = .sso
    do {
      let tokenResponse: SignInResponse = try await authenticationService.authenticate()
      try tokenStorage
        .save(accessToken: tokenResponse.accessToken, refreshToken: tokenResponse.refreshToken)

      // MARK: Sign up Ara
      step = .ara
      let userInfo: AraSignInResponse = try await araUserRepository.register(ssoInfo: tokenResponse.ssoInfo)
      try? await araUserRepository.agreeTOS(userID: userInfo.userID)

      // MARK: Sign up OTL
      step = .otl
      try await otlUserRepository.register(ssoInfo: tokenResponse.ssoInfo)

      // MARK: Sign up Taxi
      step = .taxi
      do {
        try await taxiUserRepository.bootstrap(ssoInfo: tokenResponse.ssoInfo)
      } catch where !Status.isProduction {
        // Taxi's dev server being down shouldn't keep the rest of the app from being tested.
        logger.error("Signing in without Taxi: \(error.localizedDescription, privacy: .public)")
      }

      _isAuthenticatedSubject.value = true
      logger.info("Signed in.")
      WidgetCenter.shared.reloadAllTimelines()
      scheduleRefreshTimer() // set timer on success
    } catch {
      tokenStorage.clearTokens()
      _isAuthenticatedSubject.value = false
      logger.error("Sign in failed at \(String(describing: step), privacy: .public): \(error.localizedDescription, privacy: .public)")
      cancelRefreshTimer()
      throw AuthUseCaseError.signInFailed(step: step, error)
    }
  }

  public func signOut() async throws {
    guard !isSigningOut else { return }
    isSigningOut = true
    defer { isSigningOut = false }
    let tokenStorage = self.tokenStorage
    let authenticationService = self.authenticationService

    // Wait for any refresh already in progress so logout uses the rotated token.
    if let refreshTask {
      try? await refreshTask.value
    }

    // While still signed in, so the backend knows whose device to forget. Briefly, as signing out
    // must work offline too: the next account to register this device takes it over anyway.
    if let fcmUseCase {
      await Self.waitAtMost(seconds: 5) {
        do {
          try await fcmUseCase.unregister()
        } catch {
          logger.error("Failed to unregister from notifications: \(error.localizedDescription, privacy: .public)")
        }
      }
    }

    do {
      try await AuthTokenRefreshCoordinator.shared.withExclusiveAccess {
        if let refreshToken = try? tokenStorage.readRefreshToken() {
          do {
            try await authenticationService.logout(refreshToken: refreshToken)
          } catch {
            logger.error("Remote sign out failed: \(error.localizedDescription, privacy: .public)")
          }
        }
        tokenStorage.clearTokens()
      }
    } catch {
      logger.error("Unable to coordinate sign out: \(error.localizedDescription, privacy: .public)")
      tokenStorage.clearTokens()
    }

    TimetableSelectionStore().clear()
    if let container = TimetableCacheContainer.shared {
      TimetableCache(modelContainer: container).clear()
    }
    // After the tokens and cache, so a rebuild still running finishes first and is
    // wiped, and later ones see no session. The next account on this device must
    // not inherit this schedule in Siri or Spotlight.
    await Container.shared.timetableIndexingService()?.clear()
    // Signed out before the snapshot is cleared, so a Credits load still in flight
    // hits `publishWidgetSnapshot()`'s auth guard instead of republishing it.
    _isAuthenticatedSubject.value = false
    cancelRefreshTimer()
    // Cleared before the reload, so the Credits widgets can't show this user's GPA,
    // on the watch too.
    clearSessionData()
    WidgetCenter.shared.reloadAllTimelines()
    logger.info("Signed out.")
  }

  /// Waits for `operation` for at most `seconds`, leaving it to finish on its own if it takes longer,
  /// since network requests here can't be cancelled.
  private static func waitAtMost(seconds: Double, for operation: @escaping @Sendable () async -> Void) async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      let isResumed = OSAllocatedUnfairLock(initialState: false)
      let resumeOnce: @Sendable () -> Void = {
        let isFirst = isResumed.withLock { isResumed in
          defer { isResumed = true }
          return !isResumed
        }
        if isFirst { continuation.resume() }
      }
      Task {
        await operation()
        resumeOnce()
      }
      Task {
        try? await Task.sleep(for: .seconds(seconds))
        resumeOnce()
      }
    }
  }

  /// Removes what this account left on the device once the session ends, however it ends: the
  /// stored GPA snapshot, the watch's copy of it and of the timetable, and the favourite Taxi places. Favourite routes
  /// are kept by the Taxi service with the account, so they need no clearing.
  private func clearSessionData() {
    TaxiFavoritesStore().clear()
    CreditSummarySnapshotStore().clear()
    let sessionBridgeService = Container.shared.sessionBridgeService()
    sessionBridgeService?.updateCreditSummary(nil)
    sessionBridgeService?.clearTimetable()
  }
}
