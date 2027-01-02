import Testing
import Foundation
@testable import BuddyDomain

@MainActor
@Suite("Content loading")
struct ContentLoadingTests {
  @Test func aFailureOverContentIsAnAlert() async {
    let screen = Screen(state: .loaded)
    await screen.load { throw NetworkError.noConnection }
    #expect(screen.state == .loaded)
    #expect(screen.isAlertPresented)
  }

  @Test func aFailureWithNothingToShowTakesTheScreen() async {
    let screen = Screen(state: .loading)
    await screen.load { throw NetworkError.noConnection }
    #expect(screen.state == .error(message: NetworkError.noConnection.localizedDescription))
    #expect(!screen.isAlertPresented)
  }

  @Test func aFailureAfterTheScreenIsLeftRaisesNoAlert() async {
    let screen = Screen(state: .loaded)
    let load = Task {
      await screen.load {
        // A request carries on when its task is cancelled, and can still fail.
        while !Task.isCancelled { await Task.yield() }
        throw NetworkError.noConnection
      }
    }
    load.cancel()
    await load.value
    #expect(screen.state == .loaded)
    #expect(!screen.isAlertPresented)
  }

  @Test func leavingWhileTheAlertWaitsRaisesNoAlert() async {
    let screen = Screen(state: .loaded)
    let load = Task { await screen.load { throw NetworkError.noConnection } }
    try? await Task.sleep(for: .milliseconds(100))
    load.cancel()
    await load.value
    #expect(!screen.isAlertPresented)
  }

  @Test func cancellationIsNotAnError() async {
    let screen = Screen(state: .loading)
    let load = Task {
      await screen.load { try await Task.sleep(for: .seconds(60)) }
    }
    load.cancel()
    await load.value
    // Still to be loaded when the screen is next shown.
    #expect(screen.state == .loading)
  }
}

@MainActor
private final class Screen: ContentLoading {
  var state: LoadState
  var alertState: AlertState?
  var isAlertPresented = false
  var hasContent: Bool { state == .loaded }

  init(state: LoadState) {
    self.state = state
  }

  func load(_ operation: () async throws -> Void) async {
    await load(failureTitle: "Unable to Load", retry: { }, operation)
  }
}
