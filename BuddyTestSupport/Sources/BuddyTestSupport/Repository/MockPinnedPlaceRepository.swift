//
//  MockPinnedPlaceRepository.swift
//  BuddyTestSupport
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import os
import BuddyDomain

public final class MockPinnedPlaceRepository: PinnedPlaceRepositoryProtocol, Sendable {
  private let state: OSAllocatedUnfairLock<[String]>

  public init(_ placeIDs: [String] = []) {
    state = OSAllocatedUnfairLock(initialState: placeIDs)
  }

  public var placeIDs: [String] { state.withLock { $0 } }
  public func save(_ placeIDs: [String]) { state.withLock { $0 = placeIDs } }
  public func sync() async throws {}
  public func clear() { save([]) }
}
