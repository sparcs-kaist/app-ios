//
//  MyReviewsTests.swift
//  BuddyDataTests
//

import Foundation
import Testing
import BuddyDomain

struct MyReviewsTests {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func lecture(_ id: Int, written: Bool = false) -> OTLTakenLecture {
    OTLTakenLecture(courseID: 1, lectureID: id, name: "Calculus", code: "MAS.10001", professors: [], hasWrittenReview: written)
  }

  private func review(of lectureID: Int) -> LectureReview {
    LectureReview(
      id: lectureID * 10, courseID: 1, lectureID: lectureID, courseName: "Calculus", professors: [], year: 2026,
      semester: .spring, content: "Good", like: 2, grade: "A", load: "B", speech: "C", isDeleted: false, likedByUser: false
    )
  }

  private func semester(_ year: Int, _ type: SemesterType, dropDeadline: Date?) -> Semester {
    Semester(
      year: year, semesterType: type, beginDate: now, endDate: now,
      eventDate: SemesterEventDate(
        registrationPeriodStartDate: nil, registrationPeriodEndDate: nil, addDropPeriodEndDate: nil,
        dropDeadlineDate: dropDeadline, evaluationDeadlineDate: nil, gradePostingDate: nil
      )
    )
  }

  private func makeReviews() -> MyReviews {
    MyReviews(
      history: OTLUserLectureHistory(
        semesters: [
          OTLUserLectureSemester(year: 2026, semesterType: .spring, lectures: [lecture(1, written: true), lecture(2), lecture(3, written: true)]),
          OTLUserLectureSemester(year: 2026, semesterType: .autumn, lectures: [lecture(4)])
        ],
        totalLecturesCount: 4, reviewedLecturesCount: 2, totalLikesCount: 5
      ),
      reviews: [review(of: 1)],
      semesters: [
        semester(2026, .spring, dropDeadline: now.addingTimeInterval(-60)),
        semester(2026, .autumn, dropDeadline: now.addingTimeInterval(60))
      ],
      now: now
    )
  }

  @Test func eachLectureKnowsWhetherItCanBeReviewed() {
    let reviews = makeReviews()

    #expect(reviews.semesters.map(\.id) == ["2026-Autumn", "2026-Spring"])
    // Before its drop deadline, the server refuses a review.
    #expect(reviews.semesters[0].lectures.map(\.status) == [.notOpen])
    // The third is known to be reviewed though its review is missing, so it can't be overwritten.
    #expect(reviews.semesters[1].lectures.map(\.status) == [.written(review(of: 1)), .notWritten, .unavailable])
    #expect(reviews.writtenCount == 2)
    #expect(reviews.lectureCount == 4)
  }

  @Test func filteringLeavesOutEmptySemesters() {
    let reviews = makeReviews()

    #expect(reviews.semesters(matching: .written).map { $0.lectures.map(\.id) } == [[1, 3]])
    #expect(reviews.semesters(matching: .notWritten).map { $0.lectures.map(\.id) } == [[4], [2]])
    #expect(reviews.semesters(matching: .all) == reviews.semesters)
  }
}
