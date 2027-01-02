//
//  TaxiChatUseCase.swift
//  soap
//
//  Created by Soongyu Kwon on 15/07/2025.
//

import Foundation
import UIKit
import os
import SocketIO
import BuddyDomain

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiChat")

public actor TaxiChatUseCase: TaxiChatUseCaseProtocol {
  // MARK: - Broadcasters
  private let chatBroadcaster = AsyncBroadcaster<[TaxiChat]>(replaysLatest: true)
  private let roomUpdateBroadcaster = AsyncBroadcaster<TaxiRoom>()

  public func chatStream() async -> AsyncStream<[TaxiChat]> {
    await chatBroadcaster.subscribe()
  }

  public func roomUpdateStream() async -> AsyncStream<TaxiRoom> {
    await roomUpdateBroadcaster.subscribe()
  }

  // MARK: - State
  private var room: TaxiRoom?
  private var isSocketConnected: Bool = false
  /// Whether the socket has connected since this room's chats were first asked for, so that
  /// connecting again means it was dropped for a while.
  private var hasSocketConnected: Bool = false
  /// Loading the room's chats, in progress or done; nil before it starts and after it fails.
  private var initialLoad: Task<Void, Error>?
  /// Whether the socket has delivered this room's chats.
  private var hasReceivedChats: Bool = false
  private var flatChats: [TaxiChat] = []
  /// The server's answer to the request for older chats in progress; nil until it comes.
  private var olderChats: [TaxiChat]?
  /// When this room's latest chat was sent, as of the last time it was marked read.
  private var lastReadChatTime: Date?

  private var observationTasks: [Task<Void, Never>] = []

  // MARK: - Dependency
  private let taxiChatService: TaxiChatServiceProtocol?
  private let userUseCase: UserUseCaseProtocol?
  private let taxiChatRepository: TaxiChatRepositoryProtocol?
  private let taxiRoomRepository: TaxiRoomRepositoryProtocol?
  private let authUseCase: AuthUseCaseProtocol?
  /// How long to wait for the socket to deliver the chats asked for before giving up on them.
  private let chatsTimeout: Duration

  public init(
    taxiChatService: TaxiChatServiceProtocol?,
    userUseCase: UserUseCaseProtocol?,
    taxiChatRepository: TaxiChatRepositoryProtocol?,
    taxiRoomRepository: TaxiRoomRepositoryProtocol?,
    authUseCase: AuthUseCaseProtocol?,
    chatsTimeout: Duration = .seconds(10)
  ) {
    self.taxiChatService = taxiChatService
    self.userUseCase = userUseCase
    self.taxiChatRepository = taxiChatRepository
    self.taxiRoomRepository = taxiRoomRepository
    self.authUseCase = authUseCase
    self.chatsTimeout = chatsTimeout
  }

  public func setRoom(_ room: TaxiRoom) {
    self.room = room
  }

  public func reconnect() {
    taxiChatService?.reconnect()
  }

  public func fetchInitialChats() async throws {
    if let initialLoad { return try await initialLoad.value }

    let load = Task { try await self.loadInitialChats() }
    initialLoad = load
    try await load.value
  }

  private func loadInitialChats() async throws {
    do {
      guard let taxiChatRepository, let room else { throw NetworkError.notFound }

      if observationTasks.isEmpty { await bind() }
      await prepareSocketForChats()

      try await taxiChatRepository.fetchChats(roomID: room.id)
      try await waitForChats()
    } catch {
      initialLoad = nil
      logger.error("Failed to fetch initial chats: \(error.localizedDescription, privacy: .public)")
      throw error
    }
  }

  /// The server answers a request for chats through the socket, so a request that succeeds may
  /// still bring nothing, such as when the socket isn't connected.
  private func waitForChats() async throws {
    let deadline = ContinuousClock.now + chatsTimeout
    while !hasReceivedChats {
      guard ContinuousClock.now < deadline else { throw NetworkError.timeout }
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  public func fetchOlderChats() async throws -> Bool {
    guard let taxiChatRepository, let room else { throw NetworkError.notFound }
    guard let earliest = earliestChatTime(roomID: room.id) else { return false }

    do {
      await prepareSocketForChats()
      olderChats = nil
      try await taxiChatRepository.fetchChats(roomID: room.id, before: earliest)

      // As for the first chats, the answer comes through the socket, if it comes.
      let deadline = ContinuousClock.now + chatsTimeout
      while true {
        if let olderChats {
          guard olderChats.contains(where: { $0.roomID == room.id }) else { return false }
          // Wait until they are in the chats too, or the next request would ask for them again.
          if let time = earliestChatTime(roomID: room.id), time < earliest { return true }
        }
        guard ContinuousClock.now < deadline else { throw NetworkError.timeout }
        try await Task.sleep(for: .milliseconds(50))
      }
    } catch {
      logger.error("Failed to fetch older chats: \(error.localizedDescription, privacy: .public)")
      throw error
    }
  }

  private func earliestChatTime(roomID: String) -> Date? {
    flatChats.lazy.filter { $0.roomID == roomID }.map(\.time).min()
  }

  public func sendChat(_ content: String?, type: TaxiChat.ChatType) async throws {
    guard let taxiChatRepository, let room else { return }

    // Optimistic insert
    var optimisticChat: TaxiChat?
    if let content, let userUseCase {
      let user: TaxiUser? = await userUseCase.taxiUser
      let chat = TaxiChat(
        roomID: room.id,
        type: type,
        authorID: user?.oid,
        authorName: user?.nickname,
        authorProfileURL: user?.profileImageURL,
        authorIsWithdrew: false,
        content: content,
        time: Date(),
        isValid: true,
        inOutNames: nil
      )
      optimisticChat = chat
      flatChats.append(chat)
      await chatBroadcaster.yield(flatChats)
    }

    do {
      let request = TaxiChatRequest(roomID: room.id, type: type, content: content)
      try await taxiChatRepository.sendChat(request)
    } catch {
      // Roll back the optimistic insert so a failed message doesn't look sent.
      if let optimisticChat {
        flatChats.removeAll { $0.id == optimisticChat.id }
        await chatBroadcaster.yield(flatChats)
      }
      logger.error("Failed to send chat: \(error.localizedDescription, privacy: .public)")
      throw error
    }
  }

  public func sendImage(_ content: UIImage) async throws {
    guard let taxiChatRepository, let room else { return }

    guard let imageData = content.compressForUpload(maxSizeMB: 1.0, maxDimension: 1000) else {
      return
    }

    let presignedURL: TaxiChatPresignedURL = try await taxiChatRepository.getPresignedURL(roomID: room.id)
    try await taxiChatRepository.uploadImage(presignedURL: presignedURL, imageData: imageData)
    try await taxiChatRepository.notifyImageUploadComplete(id: presignedURL.id)
  }

  private func bind() async {
    guard let taxiChatService, let room else {
      return
    }

    let roomID = room.id
    let connectionStream = await taxiChatService.connectionStream()
    let serviceChatStream = await taxiChatService.chatStream()
    let serviceRoomUpdateStream = await taxiChatService.roomUpdateStream()
    let olderChatsStream = await taxiChatService.olderChatsStream()

    // is socket(TaxiChatService) connected
    observationTasks.append(Task { [weak self] in
      for await isConnected in connectionStream {
        guard let self else { return }
        await self.setSocketConnected(isConnected)
      }
    })

    // forwards chats downstream, marking them read
    observationTasks.append(Task { [weak self] in
      for await chats in serviceChatStream {
        guard let self else { return }
        await self.handleServiceChats(chats, roomID: roomID)
      }
    })

    observationTasks.append(Task { [weak self] in
      for await chats in olderChatsStream {
        guard let self else { return }
        await self.setOlderChats(chats)
      }
    })

    // handles room updates from chat_update event
    observationTasks.append(Task { [weak self] in
      for await updatedRoomID in serviceRoomUpdateStream {
        guard let self else { return }
        guard updatedRoomID == roomID else { continue }
        await self.handleRoomUpdate(roomID: updatedRoomID)
      }
    })
  }

  /// Taxi sends the chats asked for to the socket that connected with the same access token as the
  /// request, so the token is refreshed first if it's due, then the socket made to use it.
  private func prepareSocketForChats() async {
    _ = try? await authUseCase?.getValidAccessToken()
    await taxiChatService?.connectWithCurrentAccessToken()
  }

  private func setSocketConnected(_ isConnected: Bool) async {
    let isReconnecting = isConnected && !isSocketConnected && hasSocketConnected
    isSocketConnected = isConnected
    if isConnected { hasSocketConnected = true }
    if isReconnecting { await fetchChatsMissedWhileDisconnected() }
  }

  /// Chats sent while the socket was down never reached it, so after it reconnects the ones
  /// newer than the latest this room has are asked for.
  private func fetchChatsMissedWhileDisconnected() async {
    guard let taxiChatRepository, let room,
          let latestChat = flatChats.last(where: { $0.roomID == room.id }) else {
      return
    }
    do {
      try await taxiChatRepository.fetchChats(roomID: room.id, after: latestChat.time)
    } catch {
      logger.error("Failed to fetch chats missed while disconnected: \(error.localizedDescription, privacy: .public)")
    }
  }

  private func setOlderChats(_ chats: [TaxiChat]) {
    olderChats = chats
  }

  private func handleServiceChats(_ chats: [TaxiChat], roomID: String) async {
    // The socket's chats are shared by every room you are in, so a chat in another room must
    // not mark this one read: only read when this room's latest chat changes.
    let latestChat = chats.last { $0.roomID == roomID }
    // Another of your rooms' chats don't mean this one's have arrived.
    if chats.isEmpty || latestChat != nil { hasReceivedChats = true }
    if let latestChat, latestChat.time != lastReadChatTime {
      lastReadChatTime = latestChat.time
      try? await taxiChatRepository?.readChats(roomID: roomID)
    }
    flatChats = chats
    await chatBroadcaster.yield(chats)

    // A chat sent after this room's couldn't be loaded would otherwise show without those before it.
    if latestChat != nil, initialLoad == nil {
      Task { try? await self.fetchInitialChats() }
    }
  }

  private func handleRoomUpdate(roomID: String) async {
    guard let taxiRoomRepository else { return }
    do {
      let updatedRoom: TaxiRoom = try await taxiRoomRepository.getRoom(id: roomID)
      room = updatedRoom
      await roomUpdateBroadcaster.yield(updatedRoom)
    } catch {
      logger.error("Failed to update room: \(error.localizedDescription, privacy: .public)")
    }
  }

  deinit {
    observationTasks.forEach { $0.cancel() }
  }
}
