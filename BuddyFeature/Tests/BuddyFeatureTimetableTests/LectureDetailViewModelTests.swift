import Testing
import Foundation
import Factory
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureTimetable

@MainActor
@Suite("Lecture detail", .serialized)
struct LectureDetailViewModelTests {
  private let reviews = WrittenReviews()
  private let lecture = Lecture.mock

  @Test func aReviewJustWrittenCantBeReplacedWhenReviewsDontLoadAgain() async {
    let viewModel = await makeViewModel()
    #expect(viewModel.canWriteReview(of: lecture))

    reviews.error = NetworkError.timeout
    await viewModel.reviewSaved(edited: nil, lecture: lecture)
    #expect(!viewModel.canWriteReview(of: lecture))

    reviews.error = nil
    reviews.written = [review]
    await viewModel.fetchReviews(lecture: lecture)
    #expect(viewModel.ownReview(of: lecture) == review)
    #expect(!viewModel.canWriteReview(of: lecture))
  }

  @Test func anEditedReviewStaysYoursWhenReviewsDontLoadAgain() async {
    reviews.written = [review]
    let viewModel = await makeViewModel()

    reviews.error = NetworkError.timeout
    await viewModel.reviewSaved(edited: review, lecture: lecture)
    #expect(viewModel.ownReview(of: lecture) == review)
  }

  private func makeViewModel() async -> LectureDetailViewModel {
    // Put back before anything else can run, as suites running in parallel share the container.
    Container.shared.manager.push()
    Container.shared.crashlyticsService.register { MockCrashlyticsService() }
    Container.shared.analyticsService.register { MockAnalyticsService() }
    Container.shared.foundationModelsUseCase.register { nil }
    Container.shared.friendUseCase.register { nil }
    Container.shared.campusMapRepository.register { nil }
    Container.shared.v2ReviewUseCase.register { [reviews] in reviews }
    Container.shared.v2CourseUseCase.register { TakenCourse() }
    let viewModel = LectureDetailViewModel()
    Container.shared.manager.pop()

    await viewModel.fetchCourse(courseID: lecture.courseID)
    await viewModel.fetchReviews(lecture: lecture)
    return viewModel
  }

  private var review: LectureReview {
    LectureReview(
      id: 1, courseID: lecture.courseID, lectureID: lecture.id, courseName: lecture.name, professors: [],
      year: 2025, semester: .autumn, content: "Good", like: 0, grade: "A+", load: "A+", speech: "A+",
      isDeleted: false, likedByUser: false
    )
  }
}

private final class WrittenReviews: ReviewUseCaseProtocol, @unchecked Sendable {
  var written: [LectureReview] = []
  /// Thrown when fetching the user's own reviews; the course's still load.
  var error: Error?

  func fetchReviews(courseID: Int, professorID: Int?, offset: Int, limit: Int) async throws -> LectureReviewPage {
    LectureReviewPage(reviews: [], averageGrade: 0, averageLoad: 0, averageSpeech: 0, department: nil, totalCount: 0)
  }
  func fetchWrittenReviews() async throws -> [LectureReview] {
    if let error { throw error }
    return written
  }
  func writeReview(lectureID: Int, content: String, grade: Int, load: Int, speech: Int) async throws { }
  func updateReview(reviewID: Int, content: String, grade: Int, load: Int, speech: Int) async throws { }
  func likeReview(reviewID: Int) async throws { }
  func unlikeReview(reviewID: Int) async throws { }
}

/// A course whose lecture the user has taken.
private struct TakenCourse: CourseUseCaseProtocol {
  func searchCourse(request: CourseSearchRequest) async throws -> [CourseSummary] { [] }
  func getCourse(courseID: Int) async throws -> Course {
    let lecture = Lecture.mock
    return Course(
      id: courseID, name: lecture.name, summary: "", code: lecture.code, type: lecture.type,
      department: lecture.department,
      history: [CourseHistory(year: 2025, semester: .autumn, classes: [], myLectureID: lecture.id)],
      classDuration: 0, expDuration: 0, credit: 3, creditAU: 0
    )
  }
}
