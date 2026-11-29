//
//  FriendTimetableViewEvent.swift
//  BuddyFeature
//

import BuddyDomain
import Foundation

enum FriendTimetableViewEvent: Event {
  case timetableLoaded
  case semesterChanged
  case lectureOpened
  case favoriteToggled

  var source: String { "FriendTimetableView" }

  var name: String {
    switch self {
    case .timetableLoaded:
      "friend_timetable_loaded"
    case .semesterChanged:
      "friend_timetable_semester_changed"
    case .lectureOpened:
      "friend_timetable_lecture_opened"
    case .favoriteToggled:
      "friend_timetable_favorite_toggled"
    }
  }

  var parameters: [String: Any] {
    ["source": source]
  }
}
