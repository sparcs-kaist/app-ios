//
//  FriendTimetableViewState.swift
//  BuddyDomain
//

import Foundation

public enum FriendTimetableViewState: FailableState, Equatable {
  case loading
  case loaded(FriendTimetable)
  /// The friend has neither shared a timetable nor enrolled in any lectures.
  case empty
  case error(message: String)

  public var isError: Bool {
    if case .error = self { true } else { false }
  }
}
