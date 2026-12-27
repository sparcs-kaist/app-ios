import Testing
import Foundation
import Combine
import os
import BuddyDomain
@testable import BuddyDataiOS

@Suite("Notification inbox store")
@MainActor
struct NotificationInboxStoreTests {
  @Test func signingOutRemovesDeliveredNotifications() async throws {
    let isAuthenticated = CurrentValueSubject<Bool, Never>(true)
    let removals = OSAllocatedUnfairLock(initialState: 0)
    let store = NotificationInboxStore(
      repository: nil,
      authUseCase: TaxiUnreadStoreTests.Auth(isAuthenticated: isAuthenticated),
      isInForeground: { AsyncStream { _ in } },
      removeDelivered: { removals.withLock { $0 += 1 } }
    )

    try await Task.sleep(for: .milliseconds(50))
    #expect(removals.withLock { $0 } == 0)

    isAuthenticated.send(false)
    try await Task.sleep(for: .milliseconds(50))
    #expect(removals.withLock { $0 } == 1)
    withExtendedLifetime(store) {}
  }
}
