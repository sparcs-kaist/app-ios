//
//  MockTaxiChatUseCase.swift
//  BuddyTestSupport
//

import Foundation
import UIKit
import BuddyDomain

public final class MockTaxiChatUseCase: TaxiChatUseCaseProtocol, @unchecked Sendable {
  /// Thrown by `fetchInitialChats`.
  public var fetchInitialChatsError: Error?
  public var fetchInitialChatsCallCount = 0
  /// Thrown by `sendChat`, whose chats sent otherwise go in `sentChats`.
  public var sendChatError: Error?
  public var sentChats: [String] = []

  private let chats = AsyncStream<[TaxiChat]>.makeStream()

  public init() { }

  /// Delivers chats as the socket would.
  public func deliver(_ chats: [TaxiChat]) {
    self.chats.continuation.yield(chats)
  }

  public func chatStream() async -> AsyncStream<[TaxiChat]> { chats.stream }
  public func roomUpdateStream() async -> AsyncStream<TaxiRoom> { AsyncStream { $0.finish() } }

  public func setRoom(_ room: TaxiRoom) async { }
  public func reconnect() async { }

  public func fetchInitialChats() async throws {
    fetchInitialChatsCallCount += 1
    if let fetchInitialChatsError { throw fetchInitialChatsError }
  }

  /// What each `fetchOlderChats` returns in turn, or throws; false once there are none left.
  public var olderChatsResults: [Result<Bool, Error>] = []
  public var fetchOlderChatsCallCount = 0
  /// Called by `fetchOlderChats` before it returns, such as to deliver the older chats.
  public var onFetchOlderChats: (() async -> Void)?

  public func fetchOlderChats() async throws -> Bool {
    fetchOlderChatsCallCount += 1
    await onFetchOlderChats?()
    return olderChatsResults.isEmpty ? false : try olderChatsResults.removeFirst().get()
  }
  public func sendChat(_ content: String?, type: TaxiChat.ChatType) async throws {
    if let sendChatError { throw sendChatError }
    sentChats.append(content ?? "")
  }
  public func sendImage(_ content: UIImage) async throws { }
}
