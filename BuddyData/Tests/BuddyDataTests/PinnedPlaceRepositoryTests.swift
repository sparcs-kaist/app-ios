import Foundation
import Moya
import os
import Testing
import BuddyDomain
@testable import BuddyDataCore

@Suite("Pinned places")
struct PinnedPlaceRepositoryTests {
  @Test func addsThePinsFromBeforeAccountsToTheAccounts() async throws {
    let server = PinServer(["ann": ["a", "b"]])
    let phone = Device(server, pins: ["b", "c"])

    try await phone.repository.sync()

    #expect(phone.repository.placeIDs == ["a", "b", "c"])
    #expect(server.pins["ann"] == ["a", "b", "c"])
  }

  @Test func keepsThePinsWhenTheAccountHasNone() async throws {
    let server = PinServer()
    let phone = Device(server, pins: ["b", "a"])

    try await phone.repository.sync()

    #expect(phone.repository.placeIDs == ["b", "a"])
    #expect(server.pins["ann"] == ["b", "a"])
  }

  @Test func savesNothingForSomeoneWhoHasPinnedNothing() async throws {
    let server = PinServer()

    try await Device(server).repository.sync()

    #expect(server.pins["ann"] == nil)
  }

  @Test func carriesChangesToTheUsersOtherDevice() async throws {
    let server = PinServer()
    let phone = Device(server), tablet = Device(server)
    phone.repository.save(["a", "b", "c"])
    try await phone.repository.sync()
    try await tablet.repository.sync()
    #expect(tablet.repository.placeIDs == ["a", "b", "c"])

    // Reordered and unpinned on one, then on the other.
    tablet.repository.save(["c", "a"])
    try await tablet.repository.sync()
    try await phone.repository.sync()
    #expect(phone.repository.placeIDs == ["c", "a"])

    phone.repository.save([])
    try await phone.repository.sync()
    try await tablet.repository.sync()
    #expect(tablet.repository.placeIDs.isEmpty)
  }

  @Test func sendsWhatChangedOfflineLater() async throws {
    let server = PinServer(["ann": ["a"]])
    let phone = Device(server)
    try await phone.repository.sync()

    server.isDown = true
    phone.repository.save(["a", "b"])
    await #expect(throws: (any Error).self) { try await phone.repository.sync() }
    #expect(phone.repository.placeIDs == ["a", "b"])

    // Even after the app was quit.
    server.isDown = false
    try await phone.relaunched().sync()
    #expect(server.pins["ann"] == ["a", "b"])
  }

  @Test func neverGivesOneUsersPinsToAnother() async throws {
    let server = PinServer()
    let phone = Device(server, pins: ["a"])
    try await phone.repository.sync()

    server.isDown = true
    phone.repository.save(["a", "b"])
    try? await phone.repository.sync()
    server.isDown = false
    server.user = "bob"
    try await phone.repository.sync()

    #expect(phone.repository.placeIDs.isEmpty)
    #expect(server.pins["bob"] == nil)
    #expect(server.pins["ann"] == ["a"])
  }

  @Test func signingOutLeavesNoPinsBehind() async throws {
    let server = PinServer(["ann": ["a"]])
    let phone = Device(server)
    try await phone.repository.sync()
    phone.repository.save(["a", "b"])

    phone.repository.clear()

    #expect(phone.repository.placeIDs.isEmpty)
    #expect(phone.relaunched().placeIDs.isEmpty)
    // The next user gets nothing of it, and the one who signed out finds theirs again.
    server.user = "bob"
    try await phone.repository.sync()
    #expect(phone.repository.placeIDs.isEmpty && server.pins["bob"] == nil)
    phone.repository.clear()
    server.user = "ann"
    try await phone.repository.sync()
    #expect(phone.repository.placeIDs == ["a"])
  }

  @Test(arguments: [0, 1])
  func aSyncUnderWayDoesntBringBackThePinsOfWhoSignedOut(requestsBefore: Int) async throws {
    let server = PinServer(["ann": ["a"]])
    let phone = Device(server, pins: ["b"])
    let repository = phone.repository
    let requests = OSAllocatedUnfairLock(initialState: 0)
    server.onRequest = {
      let count = requests.withLock { count in
        defer { count += 1 }
        return count
      }
      if count == requestsBefore { repository.clear() }
    }

    try? await phone.repository.sync()

    #expect(phone.repository.placeIDs.isEmpty)
    #expect(phone.relaunched().placeIDs.isEmpty)
    // Nor does it keep the next user's from being fetched.
    server.onRequest = nil
    server.user = "bob"
    try await phone.repository.sync()
    #expect(server.pins["bob"] == nil)
  }

  @Test func keepsAChangeMadeWhileSyncing() async throws {
    let server = PinServer(["ann": ["a"]])
    let phone = Device(server)
    try await phone.repository.sync()

    // One comes while the account's list is on its way, the next while the first is being sent.
    let changes = OSAllocatedUnfairLock(initialState: [["a", "b", "c"], ["a", "b"]])
    let repository = phone.repository
    server.onRequest = {
      if let change = changes.withLock({ $0.popLast() }) { repository.save(change) }
    }
    try await phone.repository.sync()

    #expect(phone.repository.placeIDs == ["a", "b", "c"])
    #expect(server.pins["ann"] == ["a", "b", "c"])
  }
}

/// A device's own storage, and the repository on it.
private struct Device {
  let repository: PinnedPlaceRepository
  private let server: PinServer
  private let suite = "PinnedPlaceTests-\(UUID().uuidString)"

  /// `pins` are ones kept by a version of the app from before they were synced.
  init(_ server: PinServer, pins: [String]? = nil) {
    self.server = server
    let defaults = UserDefaults(suiteName: suite)!
    if let pins { defaults.set(pins, forKey: "map.pinnedPlaces") }
    repository = PinnedPlaceRepository(provider: server.makeProvider(), defaults: defaults)
  }

  func relaunched() -> PinnedPlaceRepository {
    PinnedPlaceRepository(provider: server.makeProvider(), defaults: UserDefaults(suiteName: suite)!)
  }
}

/// Behaves as `/v1/me/pinned-places` does.
private final class PinServer: Sendable {
  private struct State {
    var pins: [String: [String]]
    var user = "ann"
    var isDown = false
    var onRequest: (@Sendable () -> Void)?
  }

  private let state: OSAllocatedUnfairLock<State>

  init(_ pins: [String: [String]] = [:]) {
    state = OSAllocatedUnfairLock(initialState: State(pins: pins))
  }

  var pins: [String: [String]] { state.withLock { $0.pins } }
  var user: String {
    get { state.withLock { $0.user } }
    set { state.withLock { $0.user = newValue } }
  }
  var isDown: Bool {
    get { state.withLock { $0.isDown } }
    set { state.withLock { $0.isDown = newValue } }
  }
  /// Called as each request arrives.
  var onRequest: (@Sendable () -> Void)? {
    get { state.withLock { $0.onRequest } }
    set { state.withLock { $0.onRequest = newValue } }
  }

  func makeProvider() -> MoyaProvider<PinnedPlaceTarget> {
    MoyaProvider(
      endpointClosure: { [self] target in
        onRequest?()
        let (status, body) = respond(to: target)
        return Endpoint(
          url: URL(target: target).absoluteString,
          sampleResponseClosure: { .networkResponse(status, body) },
          method: target.method,
          task: target.task,
          httpHeaderFields: target.headers
        )
      },
      stubClosure: MoyaProvider.immediatelyStub
    )
  }

  private func respond(to target: PinnedPlaceTarget) -> (Int, Data) {
    state.withLock { state in
      guard !state.isDown else { return (503, Data()) }
      if case .replace(let placeIDs) = target { state.pins[state.user] = placeIDs }
      let saved = state.pins[state.user]
      let body: [String: Any] = [
        "user_id": state.user,
        "place_ids": saved ?? [],
        "updated_at": saved == nil ? NSNull() : "2026-12-31T09:00:00.000Z"
      ]
      return (200, try! JSONSerialization.data(withJSONObject: body))
    }
  }
}
