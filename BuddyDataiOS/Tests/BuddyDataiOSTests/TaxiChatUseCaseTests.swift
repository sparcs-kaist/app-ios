import Testing
import Foundation
import BuddyDomain
@testable import BuddyDataiOS

@Suite("Taxi chat")
struct TaxiChatUseCaseTests {
  /// Held, as each `.mock` has an ID of its own.
  private let room = TaxiRoom.mock
  private let socket = Socket()
  private let chats = Chats()

  @Test func loadingReturnsOnceTheChatsArrive() async throws {
    chats.onFetch = { [socket, room] in await socket.deliver([Self.chat(roomID: room.id)]) }
    let useCase = await makeUseCase()

    try await useCase.fetchInitialChats()
    // Already loaded, so there is nothing more to ask for.
    try await useCase.fetchInitialChats()
    #expect(chats.fetchCount == 1)
  }

  @Test func aRequestThatFailsSaysSoAndCanBeTriedAgain() async throws {
    chats.fetchError = URLError(.notConnectedToInternet)
    let useCase = await makeUseCase()
    await #expect(throws: URLError.self) { try await useCase.fetchInitialChats() }

    chats.fetchError = nil
    chats.onFetch = { [socket, room] in await socket.deliver([Self.chat(roomID: room.id)]) }
    try await useCase.fetchInitialChats()
    #expect(chats.fetchCount == 2)
    // Trying again listens to the socket once, not twice.
    #expect(socket.chatStreamCount == 1)
  }

  @Test func chatsThatNeverArriveTimeOut() async {
    // Only another ride's chats come.
    chats.onFetch = { [socket] in await socket.deliver([Self.chat(roomID: "another-ride")]) }
    let useCase = await makeUseCase()

    await #expect(throws: NetworkError.self) { try await useCase.fetchInitialChats() }
  }

  @Test func aChatSentAfterLoadingFailedLoadsTheRest() async throws {
    chats.fetchError = URLError(.timedOut)
    let useCase = await makeUseCase()
    await #expect(throws: URLError.self) { try await useCase.fetchInitialChats() }

    chats.fetchError = nil
    await socket.deliver([Self.chat(roomID: room.id)])

    let deadline = ContinuousClock.now + .seconds(5)
    while chats.fetchCount < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    #expect(chats.fetchCount == 2)
  }

  @Test func olderChatsAreAskedForBeforeTheEarliest() async throws {
    let latest = Self.chat(roomID: room.id)
    let older = Self.chat(roomID: room.id, time: latest.time.addingTimeInterval(-60))
    chats.onFetch = { [socket] in await socket.deliver([latest]) }
    let useCase = await makeUseCase()
    try await useCase.fetchInitialChats()

    chats.onFetchOlder = { [socket] in
      await socket.deliver([older, latest])
      await socket.deliverOlder([older])
    }
    #expect(try await useCase.fetchOlderChats())

    chats.onFetchOlder = { [socket] in await socket.deliverOlder([]) }
    #expect(try await useCase.fetchOlderChats() == false)
    #expect(chats.olderDates == [latest.time, older.time])

    chats.onFetchOlder = nil
    await #expect(throws: NetworkError.self) { try await useCase.fetchOlderChats() }
  }

  // MARK: - Helpers

  private func makeUseCase() async -> TaxiChatUseCase {
    let useCase = TaxiChatUseCase(
      taxiChatService: socket,
      userUseCase: nil,
      taxiChatRepository: chats,
      taxiRoomRepository: nil,
      authUseCase: nil,
      chatsTimeout: .milliseconds(500)
    )
    await useCase.setRoom(room)
    return useCase
  }

  private static func chat(roomID: String, time: Date = Date()) -> TaxiChat {
    TaxiChat(
      roomID: roomID,
      type: .text,
      authorID: "rider",
      authorName: "Rider",
      authorProfileURL: nil,
      authorIsWithdrew: false,
      content: "hi",
      time: time,
      isValid: true,
      inOutNames: nil
    )
  }

  final class Socket: TaxiChatServiceProtocol, @unchecked Sendable {
    private let chats = AsyncBroadcaster<[TaxiChat]>()
    private let olderChats = AsyncBroadcaster<[TaxiChat]>()
    var chatStreamCount = 0

    func deliver(_ chats: [TaxiChat]) async { await self.chats.yield(chats) }
    func deliverOlder(_ chats: [TaxiChat]) async { await olderChats.yield(chats) }
    func olderChatsStream() async -> AsyncStream<[TaxiChat]> { await olderChats.subscribe() }

    func chatStream() async -> AsyncStream<[TaxiChat]> {
      chatStreamCount += 1
      return await chats.subscribe()
    }

    func connectionStream() async -> AsyncStream<Bool> { AsyncStream { $0.finish() } }
    func roomUpdateStream() async -> AsyncStream<String> { AsyncStream { $0.finish() } }
    func liveChatStream() async -> AsyncStream<TaxiChat> { AsyncStream { $0.finish() } }
    func connectWithCurrentAccessToken() async {}
    func reconnect() {}
    func disconnect() {}
  }

  final class Chats: TaxiChatRepositoryProtocol, @unchecked Sendable {
    var fetchError: Error?
    var fetchCount = 0
    var onFetch: (@Sendable () async -> Void)?
    var onFetchOlder: (@Sendable () async -> Void)?
    var olderDates: [Date] = []

    func fetchChats(roomID: String) async throws {
      fetchCount += 1
      if let fetchError { throw fetchError }
      await onFetch?()
    }

    func fetchChats(roomID: String, before: Date) async throws {
      olderDates.append(before)
      await onFetchOlder?()
    }
    func fetchChats(roomID: String, after: Date) async throws {}
    func sendChat(_ chat: TaxiChatRequest) async throws {}
    func readChats(roomID: String) async throws {}
    func getPresignedURL(roomID: String) async throws -> TaxiChatPresignedURL { throw CancellationError() }
    func uploadImage(presignedURL: TaxiChatPresignedURL, imageData: Data) async throws {}
    func notifyImageUploadComplete(id: String) async throws {}
  }
}
