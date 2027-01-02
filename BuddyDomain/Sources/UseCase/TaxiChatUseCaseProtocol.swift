//
//  TaxiChatUseCaseProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 05/10/2025.
//

import Foundation
import UIKit

public protocol TaxiChatUseCaseProtocol: Sendable {
  /// A fresh multicast stream of the current chat list. Each call returns an
  /// independent subscriber stream; new subscribers immediately receive the
  /// latest known chats.
  func chatStream() async -> AsyncStream<[TaxiChat]>
  /// A fresh multicast stream of room updates.
  func roomUpdateStream() async -> AsyncStream<TaxiRoom>

  func setRoom(_ room: TaxiRoom) async
  func reconnect() async
  /// Loads the room's chats, which arrive in `chatStream()`. Returns once they have, and throws if
  /// they couldn't be asked for or never came; calling it again then tries again.
  func fetchInitialChats() async throws
  /// Loads the chats before the earliest so far, which arrive in `chatStream()`. Returns once they
  /// have, with whether there were any, and throws if they couldn't be asked for or never came.
  func fetchOlderChats() async throws -> Bool
  func sendChat(_ content: String?, type: TaxiChat.ChatType) async throws
  func sendImage(_ content: UIImage) async throws
}
