//
//  PinnedPlaceRepository.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation
import BuddyDomain
import os

@preconcurrency
import Moya

public final class PinnedPlaceRepository: PinnedPlaceRepositoryProtocol {
  private enum Key {
    static let placeIDs = "map.pinnedPlaces"
    /// Whether the list has changes the account doesn't.
    static let isChanged = "map.pinnedPlaces.isChanged"
    /// Whose list it is. Missing until the first sync: pins were once kept on the device only.
    static let ownerID = "map.pinnedPlaces.ownerID"
  }

  private struct State {
    /// Counts the changes made here, to tell whether one came while the last was being sent.
    var revision = 0
    var sync: _Concurrency.Task<Void, any Error>?
  }

  private let provider: MoyaProvider<PinnedPlaceTarget>
  /// `UserDefaults` is thread-safe; the lock keeps the values in step with each other.
  private nonisolated(unsafe) let defaults: UserDefaults
  private let state = OSAllocatedUnfairLock(initialState: State())

  public init(provider: MoyaProvider<PinnedPlaceTarget>, defaults: UserDefaults = .standard) {
    self.provider = provider
    self.defaults = defaults
  }

  public var placeIDs: [String] {
    defaults.stringArray(forKey: Key.placeIDs) ?? []
  }

  public func save(_ placeIDs: [String]) {
    state.withLock { state in
      state.revision += 1
      defaults.set(placeIDs, forKey: Key.placeIDs)
      defaults.set(true, forKey: Key.isChanged)
    }
  }

  public func sync() async throws {
    // One at a time. One already running picks up whatever has changed by the time it is done.
    let sync = state.withLock { current in
      if let sync = current.sync { return sync }
      let sync = _Concurrency.Task {
        do {
          repeat { try await syncOnce() } while !finishIfUnchanged()
        } catch {
          state.withLock { $0.sync = nil }
          throw error
        }
      }
      current.sync = sync
      return sync
    }
    try await sync.value
  }

  private func syncOnce() async throws {
    let account = try await provider.request(.fetch).map(PinnedPlacesDTO.self)
    guard let upload = reconcile(with: account) else { return }
    _ = try await provider.request(.replace(placeIDs: upload.placeIDs))
    state.withLock { state in
      if state.revision == upload.revision { defaults.set(false, forKey: Key.isChanged) }
    }
  }

  /// Settles what the list is, given the account's. Returns it if the account has yet to get it.
  private func reconcile(with account: PinnedPlacesDTO) -> (placeIDs: [String], revision: Int)? {
    state.withLock { state in
      let local = placeIDs
      let ownerID = defaults.string(forKey: Key.ownerID)
      let result: [String]
      if ownerID == account.userID {
        // The last change wins, be it made here or on another device.
        let isLocalNewer = defaults.bool(forKey: Key.isChanged) || account.updatedAt == nil
        result = isLocalNewer ? local : account.placeIDs
      } else if ownerID == nil {
        // Pinned before there were accounts to keep them in: neither side's are lost.
        result = account.placeIDs + local.filter { !account.placeIDs.contains($0) }
      } else {
        // Another user's, who was signed in here before.
        result = account.placeIDs
      }
      let isChanged = result != account.placeIDs
      defaults.set(result, forKey: Key.placeIDs)
      defaults.set(isChanged, forKey: Key.isChanged)
      defaults.set(account.userID, forKey: Key.ownerID)
      return isChanged ? (result, state.revision) : nil
    }
  }

  /// Ends the sync unless something has changed since, in one step so that no change slips between.
  private func finishIfUnchanged() -> Bool {
    state.withLock { state in
      guard !defaults.bool(forKey: Key.isChanged) else { return false }
      state.sync = nil
      return true
    }
  }
}
