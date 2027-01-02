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
  associatedtype State: FailableState

  var state: State { get set }
  var alertState: AlertState? { get set }
  var isAlertPresented: Bool { get set }
  /// Whether there is anything on screen that a failure must not take away.
  var hasContent: Bool { get }
}

public extension ContentLoading {
  /// Runs `operation`, which sets `state` to loaded once what it fetched is there, going back to
  /// `.loading` first if the last attempt failed. Leaving the screen cancels its load, which then
  /// raises no alert.
  /// - Parameters:
  ///   - failureTitle: The title of the alert when there is already something on screen.
  ///   - alerts: Whether to say so when there is already something on screen. Not for a reload
  ///     nobody asked for, such as one on coming back to the screen.
  ///   - retry: What the alert's Try Again does.
  func load(
    failureTitle: String,
    alerts: Bool = true,
    retry: @escaping @MainActor () async -> Void,
    _ operation: () async throws -> Void
  ) async {
    if state.isError { state = .loading }

    let start = ContinuousClock.now
    do {
      try await operation()
    } catch is CancellationError {
      return
    } catch {
      if hasContent {
        guard alerts else { return }
        // Without a connection this fails at once, while the finger is still pulling to refresh.
        // An alert then cuts the pull short and leaves the list hanging below the top.
        try? await Task.sleep(until: start + .seconds(1), clock: .continuous)
        // Left meanwhile: the alert would come up over whatever is on screen now.
        guard !Task.isCancelled else { return }
        alertState = AlertState(title: failureTitle, message: error.localizedDescription, retry: retry)
        isAlertPresented = true
      } else {
        state = .error(message: error.localizedDescription)
      }
    }
  }
}
