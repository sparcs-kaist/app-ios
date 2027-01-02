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

  public func fetchChats(before date: Date) async { }
  public func sendChat(_ content: String?, type: TaxiChat.ChatType) async throws { }
  public func sendImage(_ content: UIImage) async throws { }
}
