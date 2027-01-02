//
//  LoadState.swift
//  BuddyDomain
//

import Foundation

/// The state of a screen that fetches what it shows, whatever else it can be in.
public protocol FailableState {
  static var loading: Self { get }
  static func error(message: String) -> Self
  var isError: Bool { get }
}

/// How far a screen has got with fetching what it shows.
public enum LoadState: FailableState, Equatable, Sendable {
  case loading
  case loaded
  case error(message: String)

  public var isError: Bool {
    if case .error = self { true } else { false }
  }
}
