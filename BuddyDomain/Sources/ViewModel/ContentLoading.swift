//
//  ContentLoading.swift
//  BuddyDomain
//

import Foundation

/// A view model that fetches what its screen shows, and lets you try again when that fails.
///
/// Every such screen treats a failure the same way: with nothing to show yet, the error takes the
/// screen's place (`LoadFailedView`); once there is something on screen it stays there, and the
/// error is an alert over it (`failureAlert`).
@MainActor
public protocol ContentLoading: AnyObject {
  var state: LoadState { get set }
  var alertState: AlertState? { get set }
  var isAlertPresented: Bool { get set }
  /// Whether there is anything on screen that a failure must not take away.
  var hasContent: Bool { get }
}

public extension ContentLoading {
  /// Runs `operation`, which sets `state` to `.loaded` once what it fetched is there, going back to
  /// `.loading` first if the last attempt failed.
  /// - Parameters:
  ///   - failureTitle: The title of the alert when there is already something on screen.
  ///   - retry: What the alert's Try Again does.
  func load(
    failureTitle: String,
    retry: @escaping @MainActor () async -> Void,
    _ operation: () async throws -> Void
  ) async {
    if case .error = state { state = .loading }

    do {
      try await operation()
    } catch {
      if hasContent {
        alertState = AlertState(title: failureTitle, message: error.localizedDescription, retry: retry)
        isAlertPresented = true
      } else {
        state = .error(message: error.localizedDescription)
      }
    }
  }
}
