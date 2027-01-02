//
//  FriendsListViewState.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 28/09/2026.
//

import Foundation

public enum FriendsListViewState: FailableState, Equatable {
  case loading
  case loaded(friends: [Friend])
  case empty
  case error(message: String)

  public var isError: Bool {
    if case .error = self { true } else { false }
  }
}
