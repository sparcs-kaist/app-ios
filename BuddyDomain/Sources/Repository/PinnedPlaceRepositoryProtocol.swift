//
//  PinnedPlaceRepositoryProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation

/// The places pinned on the map, kept on this device and in the user's account.
public protocol PinnedPlaceRepositoryProtocol: Sendable {
  /// Place IDs in the user's order, as this device has them.
  var placeIDs: [String] { get }
  /// Keeps a changed list on this device, to be sent by the next `sync()`.
  func save(_ placeIDs: [String])
  /// Sends what has changed here, or else takes what is in the account. `placeIDs` has the result.
  func sync() async throws
  /// Forgets the list on this device, for signing out. The account keeps its own.
  func clear()
}
