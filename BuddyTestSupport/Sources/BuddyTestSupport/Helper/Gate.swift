//
//  Gate.swift
//  BuddyTestSupport
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import os

/// Holds callers until it is opened, to have a request still under way while something else happens.
public final class Gate: Sendable {
  private struct State {
    var isOpen = false
    var waiting: [CheckedContinuation<Void, Never>] = []
    var arrivals: [CheckedContinuation<Void, Never>] = []
  }

  private let state = OSAllocatedUnfairLock(initialState: State())

  public init() {}

  /// Returns once the gate is open. Cancelling the task doesn't end the wait.
  public func pass() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      let arrivals = state.withLock { state -> [CheckedContinuation<Void, Never>]? in
        guard !state.isOpen else { return nil }
        state.waiting.append(continuation)
        defer { state.arrivals = [] }
        return state.arrivals
      }
      guard let arrivals else { return continuation.resume() }
      for arrival in arrivals { arrival.resume() }
    }
  }

  /// Returns once someone is held up here.
  public func someoneWaits() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      let isWaiting = state.withLock { state -> Bool in
        if !state.waiting.isEmpty { return true }
        state.arrivals.append(continuation)
        return false
      }
      if isWaiting { continuation.resume() }
    }
  }

  public func open() {
    let waiting = state.withLock { state -> [CheckedContinuation<Void, Never>] in
      defer { state.waiting = [] }
      state.isOpen = true
      return state.waiting
    }
    for continuation in waiting { continuation.resume() }
  }
}
