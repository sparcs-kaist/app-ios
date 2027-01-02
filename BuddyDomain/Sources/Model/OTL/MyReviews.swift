//
//  MyReviews.swift
//  BuddyDomain
//

import Foundation

/// The lectures a user has taken, newest semester first, each with the user's review of it.
public struct MyReviews: Equatable, Sendable {
  public struct Semester: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let lectures: [Item]
  }

  public struct Item: Identifiable, Equatable, Sendable {
    public enum Status: Equatable, Sendable {
      case written(LectureReview)
      case notWritten
      /// Its semester's drop deadline hasn't passed, until when the server takes no reviews.
      case notOpen
      /// Reviewed, going by the lecture, but the review itself wasn't among those loaded. Writing
      /// one would replace it.
      case unavailable
    }

    public var id: Int { lecture.lectureID }
    public let lecture: OTLTakenLecture
    public let status: Status

    public var isWritten: Bool {
      switch status {
      case .written, .unavailable: true
      case .notWritten, .notOpen: false
      }
    }
  }

  public enum Filter: CaseIterable, Sendable {
    case all
    case notWritten
    case written
  }

  public let semesters: [Semester]
  public let likeCount: Int

  public var lectureCount: Int { semesters.reduce(0) { $0 + $1.lectures.count } }
  public var writtenCount: Int { semesters.reduce(0) { $0 + $1.lectures.count(where: \.isWritten) } }

  /// - Parameter semesters: Where drop deadlines come from. A semester missing from it counts as
  ///   open, leaving the server to refuse.
  public init(
    history: OTLUserLectureHistory,
    reviews: [LectureReview],
    semesters: [BuddyDomain.Semester],
    now: Date = .now
  ) {
    let reviewsByLecture = Dictionary(reviews.map { ($0.lectureID, $0) }, uniquingKeysWith: { first, _ in first })
    let notOpen = Set(semesters.filter { ($0.eventDate.dropDeadlineDate ?? .distantPast) >= now }.map(\.id))

    likeCount = history.totalLikesCount
    self.semesters = history.semesters
      .sorted { ($0.year, $0.semesterType) > ($1.year, $1.semesterType) }
      .map { semester in
        Semester(
          id: semester.id,
          title: "\(semester.year) \(semester.semesterType.description)",
          lectures: semester.lectures.map { lecture in
            let status: Item.Status = if let review = reviewsByLecture[lecture.lectureID] {
              .written(review)
            } else if lecture.hasWrittenReview {
              .unavailable
            } else if notOpen.contains(semester.id) {
              .notOpen
            } else {
              .notWritten
            }
            return Item(lecture: lecture, status: status)
          }
        )
      }
  }

  /// The semesters with lectures matching `filter`, holding only those.
  public func semesters(matching filter: Filter) -> [Semester] {
    guard filter != .all else { return semesters }
    return semesters.compactMap { semester in
      let lectures = semester.lectures.filter { $0.isWritten == (filter == .written) }
      return lectures.isEmpty ? nil : Semester(id: semester.id, title: semester.title, lectures: lectures)
    }
  }
}
