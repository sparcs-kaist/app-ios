//
//  LectureFriends.swift
//  BuddyDomain
//

import Foundation

/// Friends who share a lecture with the user, from their shared timetable or their
/// enrolled lectures.
public struct LectureFriends: Equatable, Sendable {
  /// A friend, and the semester of theirs to open to see the lecture.
  public struct Entry: Identifiable, Equatable, Sendable {
    public let friend: Friend
    public let term: FriendTimetableTerm

    public var id: Int { friend.id }

    public init(friend: Friend, term: FriendTimetableTerm) {
      self.friend = friend
      self.term = term
    }
  }

  /// Friends taking this very lecture, the same section.
  public let sameLecture: [Entry]
  /// Friends who took the same course in another semester.
  public let sameCourse: [Entry]

  public var isEmpty: Bool { sameLecture.isEmpty && sameCourse.isEmpty }

  /// Each group is ordered as `ordered(_:)` describes.
  public init(sameLecture: [Entry], sameCourse: [Entry]) {
    self.sameLecture = Self.ordered(sameLecture)
    self.sameCourse = Self.ordered(sameCourse)
  }

  /// Favourites first, then the most recent semester, then by name so the order holds still.
  public static func ordered(_ entries: [Entry]) -> [Entry] {
    entries.sorted { lhs, rhs in
      if lhs.friend.isFavorite != rhs.friend.isFavorite { return lhs.friend.isFavorite }
      if lhs.term != rhs.term { return lhs.term.isNewer(than: rhs.term) }
      return lhs.friend.name.localizedStandardCompare(rhs.friend.name) == .orderedAscending
    }
  }
}
