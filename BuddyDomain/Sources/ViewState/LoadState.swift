//
//  LoadState.swift
//  BuddyDomain
//

import Foundation

/// How far a screen has got with fetching what it shows.
public enum LoadState: Equatable, Sendable {
  case loading
  case loaded
  case error(message: String)
}
