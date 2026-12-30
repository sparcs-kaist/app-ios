//
//  LectureDetailViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 02/10/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain

@MainActor
@Observable
class LectureDetailViewModel {
  enum ViewState: Equatable {
    case loading
    case loaded
    case error(message: String)
  }
  var state: ViewState = .loading
  var reviews: [LectureReview] = []
  /// Every review the user has written; `nil` until loaded, or when they couldn't be.
  private(set) var writtenReviews: [LectureReview]? = nil
  var course: Course? = nil
  /// Friends sharing this lecture or its course; `nil` until loaded, or when it couldn't be.
  var friends: LectureFriends? = nil
  /// Whether it is known if any friends share it, or that they couldn't be loaded.
  private(set) var hasFetchedFriends = false
  /// The building the class is in; `nil` until found, or when it isn't on the campus map.
  var building: CampusPlace? = nil
  /// The on-device summary of `reviews`.
  let reviewDigest = ReviewDigestModel(source: "LectureDetailView")
  /// On-device summaries of single reviews.
  let reviewSummaries = ReviewSummaryModel(source: "LectureDetailView")

  // MARK: - Dependencies
  @ObservationIgnored @Injected(
    \.v2ReviewUseCase
  ) private var reviewUseCase: ReviewUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.v2CourseUseCase
  ) private var courseUseCase: CourseUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.friendUseCase
  ) private var friendUseCase: FriendUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.crashlyticsService
  ) private var crashlyticsService: CrashlyticsServiceProtocol?
  @ObservationIgnored @Injected(
    \.analyticsService
  ) private var analyticsService: AnalyticsServiceProtocol?

  @ObservationIgnored @Injected(
    \.campusMapRepository
  ) private var campusMapRepository: CampusMapRepositoryProtocol?

  // MARK: - Own review

  var writtenReviewIDs: Set<Int> { Set(writtenReviews?.map(\.id) ?? []) }

  /// The user's review of this very lecture, not of the course in another semester.
  func ownReview(of lecture: Lecture) -> LectureReview? {
    writtenReviews?.first { $0.lectureID == lecture.id }
  }

  /// Only the lecture the user took can be reviewed, and only once it's known not to have been:
  /// the server takes a second review as a replacement for the first.
  func canWriteReview(of lecture: Lecture) -> Bool {
    guard writtenReviews != nil, ownReview(of: lecture) == nil else { return false }
    return course?.history.contains { $0.myLectureID == lecture.id } ?? false
  }

  /// Shows a review just written or, when `edited` is given, changed.
  func reviewSaved(edited: LectureReview?, lecture: Lecture) async {
    if let edited {
      reviewSummaries.discardSummary(ofReview: edited.id)
    } else {
      // These are from before it was written: kept if they can't be loaded again, they would still
      // offer to write a review, which would replace it.
      writtenReviews = nil
    }
    await fetchReviews(lecture: lecture)
  }

  // MARK: - Functions

  func fetchCourse(courseID: Int) async {
    guard let courseUseCase else { return }

    do {
      self.course = try await courseUseCase.getCourse(courseID: courseID)
      analyticsService?.logEvent(LectureDetailViewEvent.courseLoaded)
    } catch {
      crashlyticsService?.recordException(error: error)
      self.state = .error(message: error.localizedDescription)
    }
  }

  /// Not worth an error on screen: without it the detail simply has no Friends section.
  func fetchFriends(lectureID: Int) async {
    defer { hasFetchedFriends = true }
    guard let friendUseCase else { return }
    do {
      friends = try await friendUseCase.fetchLectureFriends(lectureID: lectureID)
    } catch {
      crashlyticsService?.recordException(error: error)
    }
  }

  /// Not worth an error on screen: without it the classroom is only its name.
  func fetchBuilding(of lectureClass: LectureClass?) async {
    guard let campusMapRepository, let lectureClass, lectureClass.campusCode != nil else { return }
    // Buildings hardly change, so the places as last seen will do when the building is among them.
    if let saved = await campusMapRepository.savedMap(), let building = lectureClass.building(in: saved.places) {
      self.building = building
      return
    }
    do {
      building = lectureClass.building(in: try await campusMapRepository.fetchPlaces())
    } catch {
      crashlyticsService?.recordException(error: error)
    }
  }

  func fetchReviews(lecture: Lecture) async {
    guard let reviewUseCase else { return }
    await reviewDigest.checkAvailability()
    await reviewSummaries.checkAvailability()

    async let writtenFetch: Void = fetchWrittenReviews()
    do {
      let page = try await reviewUseCase
        .fetchReviews(
          courseID: lecture.courseID,
          professorID: lecture.professors.first?.id,
          offset: 0,
          limit: 100
        )
      await writtenFetch
      self.reviews = withOwnReviewFirst(page.reviews, lecture: lecture)
      self.state = .loaded
      analyticsService?.logEvent(LectureDetailViewEvent.reviewsLoaded)
    } catch {
      crashlyticsService?.recordException(error: error)
      self.state = .error(message: error.localizedDescription)
    }
  }

  /// Not worth an error on screen: without them the reviews show as anyone's, and none can be written.
  private func fetchWrittenReviews() async {
    guard let reviewUseCase else { return }
    do {
      writtenReviews = try await reviewUseCase.fetchWrittenReviews()
    } catch {
      crashlyticsService?.recordException(error: error)
    }
  }

  /// The user's review of the lecture leads, even when it's past the reviews loaded. The loaded
  /// copy is preferred, as only that says whether the user likes it.
  private func withOwnReviewFirst(_ reviews: [LectureReview], lecture: Lecture) -> [LectureReview] {
    guard let own = ownReview(of: lecture) else { return reviews }
    let loaded = reviews.first { $0.id == own.id }
    return [loaded ?? own] + reviews.filter { $0.id != own.id }
  }

  func syllabusOpened() {
    analyticsService?.logEvent(LectureDetailViewEvent.syllabusOpened)
  }
}
