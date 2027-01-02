//
//  FriendTimetableViewModel.swift
//  BuddyFeature
//

import SwiftUI
import Observation
import Factory
import BuddyDomain

@MainActor
@Observable
final class FriendTimetableViewModel: ContentLoading {
  let friend: Friend

  // MARK: - State
  var state: FriendTimetableViewState = .loading
  /// The semesters the friend has a timetable for, newest first.
  private(set) var terms: [FriendTimetableTerm] = []
  private(set) var selectedTerm: FriendTimetableTerm?
  /// A timetable request is in flight. The table already on screen stays there meanwhile,
  /// so switching semesters swaps one table for the next instead of flashing a spinner.
  private(set) var isLoadingTimetable = false
  /// The shown semester's lectures the user takes too, by what the user shares for it.
  private(set) var sharedLectureIDs: Set<Int> = []
  /// Starts from the friend as opened, and follows the toolbar's button from there.
  private(set) var isFavorite: Bool
  /// A favourite change is being saved; the button waits for it.
  private(set) var isSavingFavorite = false
  /// Whether the friend is in class: as opened, then as the server says on each pull to refresh.
  private(set) var hasScheduleNow: Bool?
  var alertState: AlertState?
  var isAlertPresented = false

  var hasContent: Bool {
    if case .loaded = state { true } else { false }
  }

  /// How long, once the friend's semesters are in, to keep waiting for the current semester
  /// before opening on the newest instead.
  private static let currentTermGrace: Duration = .milliseconds(500)

  /// Bumped for every timetable request, so a slow answer for a semester the user
  /// has since moved off can't replace the one now selected.
  @ObservationIgnored private var generation = 0

  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.friendUseCase) private var friendUseCase: FriendUseCaseProtocol?
  @ObservationIgnored @Injected(\.timetableSharingUseCase) private var sharingUseCase: TimetableSharingUseCaseProtocol?
  @ObservationIgnored @Injected(\.v2TimetableUseCase) private var timetableUseCase: TimetableUseCaseProtocol?
  @ObservationIgnored @Injected(\.crashlyticsService) private var crashlyticsService: CrashlyticsServiceProtocol?
  @ObservationIgnored @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  /// - Parameter term: The semester to open on, such as the one a shared lecture is in.
  ///   Defaults to the current semester, or the newest when the friend has none for it.
  init(friend: Friend, term: FriendTimetableTerm? = nil) {
    self.friend = friend
    self.selectedTerm = term
    self.isFavorite = friend.isFavorite
    self.hasScheduleNow = friend.hasScheduleNow
  }

  /// Shows the change at once, and puts it back if it can't be saved.
  func toggleFavorite() async {
    guard let friendUseCase, !isSavingFavorite else { return }
    let wanted = !isFavorite
    isFavorite = wanted
    isSavingFavorite = true
    defer { isSavingFavorite = false }
    do {
      try await friendUseCase.setFavorite(id: friend.id, isFavorite: wanted)
      analyticsService?.logEvent(FriendTimetableViewEvent.favoriteToggled)
    } catch {
      isFavorite = !wanted
      crashlyticsService?.recordException(error: error)
      alertState = AlertState(
        title: String(localized: "Something Went Wrong", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  /// Loads the friend's semesters, then the selected one's timetable. Opens on the
  /// current semester, or else the newest, and keeps the selection across reloads.
  func load() async {
    guard let friendUseCase else { return }
    await load(
      failureTitle: String(localized: "Unable to Load Timetable", bundle: .module),
      retry: { [weak self] in await self?.load() }
    ) {
      do {
        // Asked alongside the friend's semesters. Usually cached and so already there; when it
        // isn't, a slow answer only gets a short grace, so it can't hold the timetable up.
        let currentTask = selectedTerm == nil ? Task { await self.currentTerm() } : nil
        let terms = try await friendUseCase.fetchSharedTimetableTerms(friendID: friend.id)
        if let currentTask,
           let current = await Self.value(of: currentTask, within: Self.currentTermGrace),
           terms.contains(current) {
          selectedTerm = current
        }
        self.terms = terms
        guard let term = selectedTerm.flatMap({ terms.contains($0) ? $0 : nil }) ?? terms.first else {
          selectedTerm = nil
          state = .empty
          return
        }
        await show(term)
      } catch {
        crashlyticsService?.recordException(error: error)
        throw error
      }
    }
  }

  /// Pull to refresh: the timetable, and whether the friend is in class now.
  func refresh() async {
    async let status: Void = refreshScheduleStatus()
    await load()
    await status
  }

  /// Only the friends list carries the in-class status. Kept as it was when that can't be read.
  private func refreshScheduleStatus() async {
    guard let friendUseCase,
          let list = try? await friendUseCase.fetchFriends(),
          let latest = list.friends.first(where: { $0.id == friend.id }) else { return }
    hasScheduleNow = latest.hasScheduleNow
  }

  func select(_ term: FriendTimetableTerm) async {
    guard term != selectedTerm, terms.contains(term) else { return }
    analyticsService?.logEvent(FriendTimetableViewEvent.semesterChanged)
    await show(term)
  }

  /// The semester under way, or `nil` when it can't be read.
  private func currentTerm() async -> FriendTimetableTerm? {
    guard let semester = try? await timetableUseCase?.getCurrentSemesters() else { return nil }
    return FriendTimetableTerm(year: semester.year, semester: semester.semesterType)
  }

  /// `task`'s answer, or `nil` when it takes longer than `timeout`. Requests can't be
  /// cancelled, so this stops waiting rather than racing them in a task group, which would
  /// wait for the slow request regardless.
  private static func value(
    of task: Task<FriendTimetableTerm?, Never>,
    within timeout: Duration
  ) async -> FriendTimetableTerm? {
    let race = FirstAnswer()
    return await withCheckedContinuation { continuation in
      race.continuation = continuation
      Task { @MainActor in race.resume(with: await task.value) }
      Task { @MainActor in
        try? await Task.sleep(for: timeout)
        race.resume(with: nil)
      }
    }
  }

  /// Compared with what the user shares for the semester, as the web does. Nothing is
  /// marked when it can't be read.
  private func ownLectureIDs(in term: FriendTimetableTerm) async -> Set<Int> {
    guard let sharingUseCase,
          let own = try? await sharingUseCase.fetchSharedTimetable(term: term) else { return [] }
    return Set(own.lectures.map(\.id))
  }

  func lectureOpened() {
    analyticsService?.logEvent(FriendTimetableViewEvent.lectureOpened)
  }

  private func show(_ term: FriendTimetableTerm) async {
    guard let friendUseCase else { return }
    generation += 1
    let request = generation
    if case .loaded = state {} else { state = .loading }
    selectedTerm = term
    isLoadingTimetable = true
    await load(
      failureTitle: String(localized: "Unable to Load Timetable", bundle: .module),
      retry: { [weak self] in await self?.show(term) }
    ) {
      do {
        async let own = ownLectureIDs(in: term)
        let timetable = try await friendUseCase.fetchSharedTimetable(friendID: friend.id, term: term)
        let ownIDs = await own
        guard request == generation else { return }
        isLoadingTimetable = false
        sharedLectureIDs = ownIDs.intersection(timetable.timetable.lectures.map(\.id))
        state = .loaded(timetable)
        analyticsService?.logEvent(FriendTimetableViewEvent.timetableLoaded)
      } catch {
        guard request == generation else { return }
        isLoadingTimetable = false
        // The timetable already on screen stays, so its semester is the one selected again.
        if case .loaded(let shown) = state { selectedTerm = shown.term }
        crashlyticsService?.recordException(error: error)
        throw error
      }
    }
  }
}

/// Resumes a continuation with whichever answer comes first, and ignores the rest.
@MainActor
private final class FirstAnswer {
  var continuation: CheckedContinuation<FriendTimetableTerm?, Never>?

  func resume(with term: FriendTimetableTerm?) {
    continuation?.resume(returning: term)
    continuation = nil
  }
}
