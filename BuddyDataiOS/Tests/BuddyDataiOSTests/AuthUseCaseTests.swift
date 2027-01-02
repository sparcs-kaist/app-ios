import Testing
import Foundation
import Combine
import Synchronization
import BuddyDomain
import BuddyDataCore
import Factory
@testable import BuddyDataiOS

@Suite("Session preservation", .serialized)
@MainActor
struct AuthUseCaseTests {
  @Test(arguments: [NetworkError.noConnection, .timeout, .serverError(statusCode: 503),
    .unknown(underlying: URLError(.cancelled))])
  func transientRefreshFailurePreservesSession(error: NetworkError) async throws {
    let fixture = Fixture()
    fixture.service.result = .failure(error)

    await #expect(throws: AuthUseCaseError.self) { try await fixture.auth.refreshAccessToken(force: true) }

    #expect(fixture.storage.getRefreshToken() == "refresh-old")
    #expect(fixture.storage.clearCount == 0)
    #expect(isAuthenticated(fixture.auth))
  }

  @Test func unavailableKeychainDoesNotEraseTokensAndCanRecover() async throws {
    let fixture = Fixture()
    fixture.storage.readError = KeychainError(status: -25308) // errSecInteractionNotAllowed

    await #expect(throws: KeychainError.self) { try await fixture.auth.refreshAccessToken(force: true) }
    #expect(fixture.storage.clearCount == 0)
    #expect(isAuthenticated(fixture.auth))
    #expect(fixture.service.refreshCount == 0)

    fixture.storage.readError = nil
    #expect(try await fixture.auth.getValidAccessToken() == "access-new")
    #expect(fixture.storage.getRefreshToken() == "refresh-new")
  }

  @Test func confirmedMissingRefreshTokenRequiresSignIn() async throws {
    let fixture = Fixture()
    fixture.storage.refreshToken = nil

    await #expect(throws: AuthUseCaseError.self) { try await fixture.auth.refreshAccessToken(force: true) }
    #expect(fixture.storage.getAccessToken() == nil)
    #expect(fixture.storage.clearCount == 1)
    #expect(!isAuthenticated(fixture.auth))
  }

  @Test func rejectedRefreshTokenRequiresSignIn() async throws {
    let fixture = Fixture()
    fixture.service.result = .failure(NetworkError.unauthorized)

    await #expect(throws: AuthUseCaseError.self) { try await fixture.auth.refreshAccessToken(force: true) }
    #expect(fixture.storage.getRefreshToken() == nil)
    #expect(fixture.storage.getAccessToken() == nil)
    #expect(fixture.storage.clearCount == 1)
    #expect(!isAuthenticated(fixture.auth))
  }

  @Test func failedTokenWritePreservesSession() async throws {
    let fixture = Fixture()
    fixture.storage.saveError = KeychainError(status: -25308)

    await #expect(throws: AuthUseCaseError.self) { try await fixture.auth.refreshAccessToken(force: true) }
    #expect(fixture.storage.getRefreshToken() == "refresh-old")
    #expect(fixture.storage.clearCount == 0)
    #expect(isAuthenticated(fixture.auth))
  }

  @Test func concurrentRequestsShareOneRefresh() async throws {
    let fixture = Fixture()
    fixture.service.delay = .milliseconds(100)

    try await withThrowingTaskGroup(of: String.self) { group in
      for _ in 0..<20 {
        group.addTask { try await fixture.auth.getValidAccessToken() }
      }
      for try await token in group { #expect(token == "access-new") }
    }
    #expect(fixture.service.refreshCount == 1)
  }

  @Test func validTokensRemainUsableDuringRefreshCooldown() async throws {
    let fixture = Fixture()
    fixture.service.result = .failure(NetworkError.noConnection)
    await #expect(throws: AuthUseCaseError.self) { try await fixture.auth.refreshAccessToken(force: true) }
    try fixture.storage.save(accessToken: "access-from-widget", refreshToken: "refresh-from-widget")

    try await fixture.auth.refreshAccessToken(force: false)
    #expect(try await fixture.auth.getValidAccessToken() == "access-from-widget")
    #expect(fixture.service.refreshCount == 1)
  }

  @Test func appAndWidgetCallersShareOneRefreshAndPersistRotation() async throws {
    let fixture = Fixture()
    fixture.service.delay = .milliseconds(100)
    let secondAuth = fixture.makeAuth()

    async let first = fixture.auth.refreshAccessToken(force: true)
    async let second = secondAuth.refreshAccessToken(force: true)
    _ = try await (first, second)

    #expect(fixture.service.refreshCount == 1)
    #expect(fixture.storage.getAccessToken() == "access-new")
    #expect(fixture.storage.getRefreshToken() == "refresh-new")
  }

  @Test(arguments: [true, false])
  func endingTheSessionClearsTheWatchAndThePins(bySigningOut: Bool) async throws {
    let watch = WatchSpy()
    let pins = PinSpy()
    // Restored afterwards, as the other tests use the app's own registration.
    Container.shared.manager.push()
    defer { Container.shared.manager.pop() }
    Container.shared.sessionBridgeService.register { watch }
    Container.shared.pinnedPlaceRepository.register { pins }
    let fixture = Fixture()

    if bySigningOut {
      try await fixture.auth.signOut()
    } else {
      fixture.service.result = .failure(NetworkError.unauthorized)
      try? await fixture.auth.refreshAccessToken(force: true)
    }

    #expect(watch.timetableClearCount.withLock { $0 } == 1)
    #expect(watch.creditClearCount.withLock { $0 } == 1)
    #expect(pins.clearCount.withLock { $0 } == 1)
  }

  @Test func signOutWaitsForRotationAndRevokesLatestToken() async throws {
    let fixture = Fixture()
    fixture.service.delay = .milliseconds(100)
    let refresh = Task { try await fixture.auth.refreshAccessToken(force: true) }
    while fixture.service.refreshCount == 0 { await Task.yield() }

    try await fixture.auth.signOut()
    try await refresh.value

    #expect(fixture.service.logoutToken == "refresh-new")
    #expect(fixture.storage.getRefreshToken() == nil)
    #expect(!isAuthenticated(fixture.auth))
  }

  @Test func remoteSignOutFailureStillClearsLocalSession() async throws {
    let fixture = Fixture()
    fixture.service.logoutError = NetworkError.noConnection

    try await fixture.auth.signOut()

    #expect(fixture.storage.getAccessToken() == nil)
    #expect(fixture.storage.getRefreshToken() == nil)
    #expect(!isAuthenticated(fixture.auth))
  }

  private func isAuthenticated(_ auth: AuthUseCase) -> Bool {
    var value = false
    let subscription = auth.isAuthenticatedPublisher.sink { value = $0 }
    subscription.cancel()
    return value
  }
}

private final class PinSpy: PinnedPlaceRepositoryProtocol, Sendable {
  let clearCount = Mutex(0)

  var placeIDs: [String] { [] }
  func save(_ placeIDs: [String]) {}
  func sync() async throws {}
  func clear() { clearCount.withLock { $0 += 1 } }
}

private final class WatchSpy: SessionBridgeServiceProtocol, Sendable {
  let timetableClearCount = Mutex(0)
  let creditClearCount = Mutex(0)

  func start() {}
  func updateTimetable(_ timetable: Timetable) {}
  func clearTimetable() { timetableClearCount.withLock { $0 += 1 } }
  func updateSelectedTheme() {}
  func updateCreditSummary(_ snapshot: CreditSummarySnapshot?) {
    if snapshot == nil { creditClearCount.withLock { $0 += 1 } }
  }
}

@MainActor
private final class Fixture {
  let storage = TestTokenStorage()
  let service = TestAuthenticationService()
  lazy var auth = makeAuth()

  init() { _ = auth }

  func makeAuth() -> AuthUseCase {
    AuthUseCase(authenticationService: service, tokenStorage: storage,
      araUserRepository: nil, otlUserRepository: nil, taxiUserRepository: nil)
  }
}

@MainActor
private final class TestAuthenticationService: AuthenticationServiceProtocol {
  var result: Result<TokenResponse, Error> = .success(.init(accessToken: "access-new", refreshToken: "refresh-new"))
  var delay: Duration = .zero
  private(set) var refreshCount = 0
  private(set) var logoutToken: String?
  var logoutError: (any Error)?

  func authenticate() async throws -> SignInResponse { throw AuthenticationServiceError.userCancelled }

  func refreshAccessToken(refreshToken: String) async throws -> TokenResponse {
    refreshCount += 1
    try await Task.sleep(for: delay)
    return try result.get()
  }

  func logout(refreshToken: String) async throws {
    logoutToken = refreshToken
    if let logoutError { throw logoutError }
  }

}

private final class TestTokenStorage: TokenStorageProtocol, Sendable {
  private struct State {
    var accessToken: String? = "access-old"
    var refreshToken: String? = "refresh-old"
    var expired = true
    var readError: (any Error)?
    var saveError: (any Error)?
    var clearCount = 0
  }
  private let state = Mutex(State())
  var tokenStatePublisher: AnyPublisher<TokenState?, Never> { Just(nil).eraseToAnyPublisher() }
  var currentTokenState: TokenState? { nil }
  var clearCount: Int { state.withLock { $0.clearCount } }
  var refreshToken: String? {
    get { state.withLock { $0.refreshToken } }
    set { state.withLock { $0.refreshToken = newValue } }
  }
  var readError: (any Error)? {
    get { state.withLock { $0.readError } }
    set { state.withLock { $0.readError = newValue } }
  }
  var saveError: (any Error)? {
    get { state.withLock { $0.saveError } }
    set { state.withLock { $0.saveError = newValue } }
  }
  func getAccessToken() -> String? { state.withLock { $0.accessToken } }
  func getRefreshToken() -> String? { try? readRefreshToken() }
  func readRefreshToken() throws -> String? {
    try state.withLock {
      if let error = $0.readError { throw error }
      return $0.refreshToken
    }
  }
  func isTokenExpired() -> Bool { state.withLock { $0.expired } }
  func getTokenExpirationDate() -> Date? { nil }
  func save(accessToken: String, refreshToken: String?) throws {
    try state.withLock {
      if let error = $0.saveError { throw error }
      $0.accessToken = accessToken
      $0.refreshToken = refreshToken
      $0.expired = false
    }
  }
  func clearTokens() {
    state.withLock {
      $0.accessToken = nil
      $0.refreshToken = nil
      $0.expired = true
      $0.clearCount += 1
    }
  }
}
