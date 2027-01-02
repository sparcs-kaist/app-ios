//
//  MyReviewsViewModel.swift
//  BuddyFeature
//

import Foundation
import Observation
import Factory
import BuddyDomain

@MainActor
@Observable
final class MyReviewsViewModel: MyReviewsViewModelProtocol, ContentLoading {
  // MARK: - Properties
  var state: MyReviewsViewState = .loading
  var alertState: AlertState?
  var isAlertPresented: Bool = false

  /// What's shown is from before a review was saved: the lecture just reviewed would still offer
  /// to write a review, which would replace it.
  @ObservationIgnored private var isOutOfDate = false

  var hasContent: Bool {
    guard !isOutOfDate, case .loaded = state else { return false }
    return true
  }

  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  @ObservationIgnored @Injected(\.v2LectureUseCase) private var lectureUseCase: LectureUseCaseProtocol?
  @ObservationIgnored @Injected(\.v2ReviewUseCase) private var reviewUseCase: ReviewUseCaseProtocol?
  @ObservationIgnored @Injected(\.v2TimetableUseCase) private var timetableUseCase: TimetableUseCaseProtocol?
  @ObservationIgnored @Injected(\.crashlyticsService) private var crashlyticsService: CrashlyticsServiceProtocol?
  @ObservationIgnored @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  // MARK: - Functions
  func load() async {
    if case .loaded = state { return }
    state = .loading
    await fetch()
  }

  func refresh() async {
    await fetch()
  }

  func reviewSaved() async {
    analyticsService?.logEvent(MyReviewsViewEvent.reviewSaved)
    isOutOfDate = true
    await fetch()
  }

  // MARK: - Private
  private func fetch() async {
    await load(
      failureTitle: String(localized: "Couldn’t Load Your Reviews", bundle: .module),
      retry: { [weak self] in await self?.refresh() }
    ) {
      do {
        state = .loaded(try await fetchMyReviews())
        isOutOfDate = false
        analyticsService?.logEvent(MyReviewsViewEvent.reviewsLoaded)
      } catch {
        // Leaving the screen cancels its load; the next appearance starts another.
        guard !Task.isCancelled else { return }
        crashlyticsService?.recordException(error: error)
        throw error
      }
    }
  }

  private func fetchMyReviews() async throws -> MyReviews {
    guard let userUseCase, let lectureUseCase, let reviewUseCase else { throw MyReviewsError.unavailable }
    if await userUseCase.otlUser == nil {
      try await userUseCase.fetchOTLUser()
    }
    guard let userID = await userUseCase.otlUser?.id else { throw MyReviewsError.unavailable }

    async let history = lectureUseCase.fetchUserLectureHistory(userID: userID)
    async let reviews = reviewUseCase.fetchWrittenReviews()
    // Not worth failing over: without them the server still refuses a review written too early.
    async let semesters = try? timetableUseCase?.getSemesters()

    return MyReviews(
      history: try await history,
      reviews: try await reviews,
      semesters: await semesters ?? []
    )
  }
}

private enum MyReviewsError: LocalizedError {
  case unavailable

  var errorDescription: String? { String(localized: "Unexpected Error", bundle: .module) }
}
