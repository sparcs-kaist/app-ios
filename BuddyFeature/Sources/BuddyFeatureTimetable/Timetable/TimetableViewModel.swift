//
//  TimetableViewModel.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 28/02/2026.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import WidgetKit
import Network

@MainActor
@Observable
public final class TimetableViewModel {
  @ObservationIgnored @Injected(
    \.v2TimetableUseCase
  ) private var timetableUseCase: TimetableUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.crashlyticsService
  ) private var crashlyticsService: CrashlyticsServiceProtocol?
  @ObservationIgnored @Injected(
    \.analyticsService
  ) private var analyticsService: AnalyticsServiceProtocol?
  @ObservationIgnored @Injected(
    \.timetableIndexingService
  ) private var timetableIndexingService: TimetableIndexingServiceProtocol?

  public var alertState: AlertState? = nil
  public var isAlertPresented: Bool = false

  @ObservationIgnored private let selectionStore: TimetableSelectionStore

  public var semesters: [Semester] = []
  public var selectedSemester: Semester? = nil {
    didSet {
      guard selectedSemester != oldValue else { return }
      if !isRestoringSemester { hasChosenSemester = true }
      timetableListTask?.cancel()
      timetableLoadTask?.cancel()
      timetables = []
      timetable = nil
      candidateLecture = nil
      lastUpdated = nil
      isShowingSavedData = false
      isAwaitingFreshTable = false
      loadError = nil
      refreshFailures.subtract(["list", "table"])
      offlineFailures.subtract(["list", "table"])
      // Each semester reopens on the timetable last chosen in it.
      selectedTimetableID = selectedSemester.flatMap { selectionStore.selection(for: $0)?.timetableID }
      timetableListTask = Task {
        await updateTimetableList()
      }
    }
  }

  /// Set once the person picks a semester; until then the current semester wins.
  @ObservationIgnored private var hasChosenSemester = false
  @ObservationIgnored private var isRestoringSemester = false

  @ObservationIgnored private var timetableListTask: Task<Void, Never>?
  @ObservationIgnored private var widgetReloadTask: Task<Void, Never>?
  @ObservationIgnored private var timetableLoadTask: Task<Void, Never>?

  var timetables: [TimetableSummary] = []
  var selectedTimetableID: Int? = nil {
    didSet {
      if let selectedSemester {
        selectionStore.save(semester: selectedSemester, timetableID: selectedTimetableID)
        if selectedTimetableID != oldValue {
          // Siri, Spotlight and Mirror-mode widgets follow the selected timetable.
          timetableIndexingService?.scheduleReindex()
          scheduleWidgetReload()
        }
      }
      timetableLoadTask?.cancel()
      if selectedTimetableID != oldValue {
        timetable = nil
        candidateLecture = nil
        lastUpdated = nil
        isShowingSavedData = false
        isAwaitingFreshTable = false
        loadError = nil
      }
      timetableLoadTask = Task {
        await loadTimetable()
      }
    }
  }
  public var timetable: Timetable? = nil
  var timetableWithCandidate: Timetable? {
    guard let timetable else { return nil }

    // Once the lecture is in the table, a preview of it would draw it twice.
    if let candidateLecture, !timetable.contains(candidateLecture) {
      var table = timetable
      table.lectures.append(candidateLecture)

      return table
    }

    return timetable
  }
  var candidateLecture: Lecture? = nil

  public var isLoading: Bool = true
  public private(set) var isShowingSavedData = false
  /// The saved table was just shown for a new selection and its network request is
  /// still pending; the saved-data header waits for the result instead of flashing.
  private var isAwaitingFreshTable = false
  public private(set) var lastUpdated: Date?
  public private(set) var loadError: String?
  private var refreshFailures: Set<String> = []
  private var offlineFailures: Set<String> = []
  private var networkUnavailable = false
  @ObservationIgnored private var loadGeneration = 0
  @ObservationIgnored private var listGeneration = 0
  /// Lecture edits under way, and whether any two overlapped. Their answers can arrive in
  /// any order, so after an overlap none is trusted and the table is loaded afresh instead.
  @ObservationIgnored private var editsInFlight = 0
  @ObservationIgnored private var editsOverlapped = false
  @ObservationIgnored private var setupGeneration = 0
  @ObservationIgnored private var isRefreshing = false
  public var isOffline: Bool { networkUnavailable || !offlineFailures.isEmpty }
  public var isReadOnly: Bool { isOffline || !refreshFailures.isEmpty || isShowingSavedData }
  public var showsSavedStatus: Bool {
    (isShowingSavedData && !isAwaitingFreshTable) || !refreshFailures.isEmpty || isOffline
  }
  /// Duplicating replays every lecture and activity, so it is slow enough that the
  /// menu entry must not be tappable twice.
  public var isDuplicatingTable: Bool = false
  /// While a lecture is being added, so a second tap can't race the first.
  @ObservationIgnored private var isAddingLecture = false

  public init(selectionStore: TimetableSelectionStore = .init(), timetableUseCase: TimetableUseCaseProtocol? = nil) {
    self.selectionStore = selectionStore
    if let timetableUseCase { self.timetableUseCase = timetableUseCase }
  }

  public func setup() async {
    guard let timetableUseCase else { return }
    setupGeneration += 1
    let generation = setupGeneration
    let cached = await timetableUseCase.cachedState(semester: nil, timetableID: nil)
    guard !Task.isCancelled, generation == setupGeneration else { return }
    if semesters.isEmpty { semesters = cached.semesters ?? [] }
    if selectedSemester == nil { restoreSelection(current: cached.currentSemester) }
    isLoading = semesters.isEmpty
    defer { if generation == setupGeneration { isLoading = false } }

    do {
      let fresh = try await timetableUseCase.refreshSemesters()
      try Task.checkCancellation()
      guard generation == setupGeneration else { return }
      semesters = fresh
      isLoading = false
      succeeded("semesters")
      restoreSelection(current: cached.currentSemester.flatMap { fresh.contains($0) ? $0 : nil }, authoritative: true)
    } catch is CancellationError { return }
    catch {
      guard !Task.isCancelled, generation == setupGeneration else { return }
      failed(error, resource: "semesters")
    }
    do {
      let current = try await timetableUseCase.refreshCurrentSemester()
      try Task.checkCancellation()
      guard generation == setupGeneration else { return }
      succeeded("current")
      restoreSelection(current: current, authoritative: !refreshFailures.contains("semesters"))
    } catch is CancellationError { return }
    catch {
      guard !Task.isCancelled, generation == setupGeneration else { return }
      failed(error, resource: "current")
    }
    if selectedSemester == nil {
      loadError = String(localized: "Connect to the internet to download your timetable.", bundle: .module)
    }
  }

  /// Opens on the current semester, each launch. A semester the person picked
  /// themselves stays, even if the current semester is only learned afterwards.
  /// Without a current semester yet (offline, nothing cached), the last semester
  /// viewed stands in until one arrives.
  private func restoreSelection(current: Semester?, authoritative: Bool = false) {
    if hasChosenSemester, let selectedSemester, semesters.contains(selectedSemester) { return }
    if let current, semesters.isEmpty || semesters.contains(current) {
      setRestoredSemester(current)
      return
    }
    if let selectedSemester, semesters.contains(selectedSemester) { return }
    if let saved = selectionStore.selection {
      if let semester = semesters.first(where: saved.matches) {
        setRestoredSemester(semester)
        return
      }
      // An incomplete saved semester list cannot invalidate a persisted preference.
      if !authoritative { return }
    }
    if let current { setRestoredSemester(current) }
  }

  private func setRestoredSemester(_ semester: Semester) {
    isRestoringSemester = true
    selectedSemester = semester
    isRestoringSemester = false
  }

  /// Also refresh navigation so an offline cold launch can recover.
  public func refresh() async {
    guard !isRefreshing else { return }
    isRefreshing = true
    defer { isRefreshing = false }
    await setup()
    await updateTimetableList()
    await loadTimetable()
  }

  public func observeConnectivity() async {
    let monitor = NWPathMonitor()
    let changes = AsyncStream<Bool>(bufferingPolicy: .bufferingNewest(1)) { continuation in
      monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
      continuation.onTermination = { _ in monitor.cancel() }
      monitor.start(queue: DispatchQueue(label: "org.sparcs.soap.timetable-connectivity"))
    }
    for await connected in changes {
      let shouldRefresh = connected && (networkUnavailable || !refreshFailures.isEmpty)
      networkUnavailable = !connected
      if shouldRefresh { await refresh() }
    }
  }

  private func succeeded(_ resource: String) {
    refreshFailures.remove(resource)
    offlineFailures.remove(resource)
  }

  private func failed(_ error: Error, resource: String) {
    refreshFailures.insert(resource)
    offlineFailures.remove(resource)
    if case NetworkError.noConnection = underlyingError(error) { offlineFailures.insert(resource) }
    crashlyticsService?.recordException(error: error)
  }

  private func underlyingError(_ error: Error) -> Error {
    if case AuthUseCaseError.refreshFailed(let cause) = error { return underlyingError(cause) }
    return error
  }

  private func canKeepSavedData(after error: Error) -> Bool {
    switch underlyingError(error) {
    case NetworkError.unauthorized, NetworkError.notFound, AuthUseCaseError.noAccessToken: return false
    default: return true
    }
  }

  private func requireOnline() throws {
    if isReadOnly { throw NetworkError.noConnection }
  }

  /// Adds `lecture` to the selected timetable.
  ///
  /// - Parameter replacingConflicts: Set once the user has agreed to replace whatever the
  ///   lecture overlaps: those lectures and activities are removed first. Without it, an
  ///   overlapping lecture isn't added.
  func addLecture(lecture: Lecture, replacingConflicts: Bool = false) async {
    guard !isReadOnly, !isAddingLecture else { return }
    guard let timetableUseCase,
          let selectedTimetableID else { return }
    // A second tap while the first add is in flight would race it.
    isAddingLecture = true
    defer { isAddingLecture = false }
    beginEdit()
    var edited: Timetable?
    defer { endEdit(showing: edited, id: selectedTimetableID) }

    do {
      // Check against the server's copy, which may have changed since the search opened.
      let current = try await timetableUseCase.refreshTable(id: selectedTimetableID)
      // Shown at once, so a lecture already added on another device, or whatever the lecture
      // clashes with, is on screen rather than only behind a silent return or an alert.
      showRefreshedTable(current, id: selectedTimetableID)
      guard !current.contains(lecture) else { return }
      let overlapping = current.overlapping(with: lecture)
      let updated: Timetable
      if overlapping.lectures.isEmpty && overlapping.activities.isEmpty {
        updated = try await timetableUseCase.addLecture(timetableID: selectedTimetableID, lectureID: lecture.id)
      } else {
        guard replacingConflicts else { throw TimetableActivityError.overlap }
        // One batch, which the server applies all together or not at all: a failure
        // leaves every lecture and activity where it was, with nothing to put back.
        let removals: [TimetableItemChange] = overlapping.lectures.map { .removeLecture(lectureID: $0.id) }
          + overlapping.activities.map { .removeActivity(activityID: $0.id) }
        updated = try await timetableUseCase.applyChanges(
          timetableID: selectedTimetableID,
          changes: removals + [.addLecture(lectureID: lecture.id)]
        )
        analyticsService?.logEvent(TimetableViewEvent.lectureReplaced)
      }
      analyticsService?.logEvent(TimetableViewEvent.lectureAdded)
      TimetableOnboarding.lectureAdded()
      edited = updated
			WidgetCenter.shared.reloadAllTimelines()
    } catch {
      crashlyticsService?.recordException(error: error)
      alertState = .init(
        title: String(localized: "Unable to add lecture.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  private func beginEdit() {
    if editsInFlight > 0 { editsOverlapped = true }
    editsInFlight += 1
  }

  /// Shows what the last edit left, or, after edits overlapped, loads the table afresh.
  private func endEdit(showing table: Timetable?, id: Int) {
    editsInFlight -= 1
    guard editsInFlight == 0 else { return }
    if editsOverlapped {
      editsOverlapped = false
      guard selectedTimetableID == id else { return }
      timetableLoadTask?.cancel()
      timetableLoadTask = Task { await loadTimetable() }
    } else if let table {
      showEditedTable(table, id: id)
    }
  }

  /// Puts the table an edit answered with on screen, if it is still the one selected.
  /// It is the server's copy after the edit, so there is nothing to fetch again.
  private func showEditedTable(_ table: Timetable, id: Int) {
    guard selectedTimetableID == id else { return }
    timetableLoadTask?.cancel()
    // Also turns away a load already under way, such as a refresh, whose table predates the edit.
    loadGeneration += 1
    timetable = table
    lastUpdated = .now
    isShowingSavedData = false
    isAwaitingFreshTable = false
    loadError = nil
  }

  /// Puts a table just fetched from the server on screen, if it is still the one selected.
  private func showRefreshedTable(_ table: Timetable, id: Int) {
    guard selectedTimetableID == id, table != timetable else { return }
    timetableLoadTask?.cancel()
    timetable = table
    lastUpdated = .now
    WidgetCenter.shared.reloadAllTimelines()
  }

  func saveActivity(timetableID: Int, activityID: Int?, draft: TimetableActivityDraft) async throws {
    try requireOnline()
    guard let timetableUseCase else { throw NetworkError.unauthorized }
    timetableLoadTask?.cancel()
    let updated = try await timetableUseCase.saveActivity(timetableID: timetableID, activityID: activityID, draft: draft)
    if selectedTimetableID == timetableID { timetable = updated }
    WidgetCenter.shared.reloadAllTimelines()
  }

  func refreshActivities(timetableID: Int) async throws {
    guard let timetableUseCase else { throw NetworkError.unauthorized }
    timetableLoadTask?.cancel()
    let updated = try await timetableUseCase.refreshTable(id: timetableID)
    if selectedTimetableID == timetableID { timetable = updated }
    WidgetCenter.shared.reloadAllTimelines()
  }

  func deleteActivity(_ activity: TimetableActivity) async {
    guard !isReadOnly else { return }
    guard let timetableUseCase, let selectedTimetableID else { return }
    do {
      timetableLoadTask?.cancel()
      let updated = try await timetableUseCase.deleteActivity(timetableID: selectedTimetableID, activityID: activity.id)
      if self.selectedTimetableID == selectedTimetableID { timetable = updated }
      WidgetCenter.shared.reloadAllTimelines()
    } catch {
      alertState = .init(title: String(localized: "Unable to delete activity.", bundle: .module), message: error.localizedDescription)
      isAlertPresented = true
    }
  }

  func deleteLecture(lecture: Lecture) async {
    guard !isReadOnly else { return }
    guard let timetableUseCase,
          let selectedTimetableID else { return }
    beginEdit()
    var edited: Timetable?
    defer { endEdit(showing: edited, id: selectedTimetableID) }

    do {
      let updated = try await timetableUseCase.deleteLecture(timetableID: selectedTimetableID, lectureID: lecture.id)
      analyticsService?.logEvent(TimetableViewEvent.lectureDeleted)
      edited = updated
			WidgetCenter.shared.reloadAllTimelines()
    } catch {
      crashlyticsService?.recordException(error: error)
      alertState = .init(
        title: String(localized: "Unable to delete lecture.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  func loadTimetable() async {
    guard let timetableUseCase, let semester = selectedSemester else { return }
    loadGeneration += 1
    let generation = loadGeneration
    let tableID = selectedTimetableID
    let cached = await timetableUseCase.cachedState(semester: semester, timetableID: tableID)
    guard !Task.isCancelled, generation == loadGeneration,
          selectedSemester == semester, selectedTimetableID == tableID else { return }
    // Seed an empty selection from disk. A routine refresh must not downgrade
    // the displayed table to saved data while its network request is pending.
    if timetable == nil, let table = cached.timetable {
      timetable = table
      lastUpdated = cached.updatedAt
      isShowingSavedData = true
      isAwaitingFreshTable = true
      loadError = nil
    }

    do {
      let result: Timetable

      if let tableID {
        result = try await timetableUseCase.refreshTable(id: tableID)
      } else {
        result = try await timetableUseCase.refreshMyTable(semester: semester)
      }

      try Task.checkCancellation()
      guard generation == loadGeneration, selectedSemester == semester, selectedTimetableID == tableID else { return }
      timetable = result
      lastUpdated = .now
      isShowingSavedData = false
      isAwaitingFreshTable = false
      loadError = nil
      succeeded("table")
			WidgetCenter.shared.reloadAllTimelines()
    } catch is CancellationError {
      // ignore
    } catch {
      guard !Task.isCancelled, generation == loadGeneration,
            selectedSemester == semester, selectedTimetableID == tableID else { return }
      failed(error, resource: "table")
      isAwaitingFreshTable = false
      if !canKeepSavedData(after: error) { timetable = nil; lastUpdated = nil }
      isShowingSavedData = timetable != nil
      if timetable == nil {
        loadError = isOffline
          ? String(localized: "This timetable isn’t available offline. Connect to download it.", bundle: .module)
          : error.localizedDescription
      }
    }
  }

  func updateTimetableList() async {
    guard let timetableUseCase,
          let selectedSemester
    else { return }
    listGeneration += 1
    let generation = listGeneration
    let cached = await timetableUseCase.cachedState(semester: selectedSemester, timetableID: nil)
    guard !Task.isCancelled, generation == listGeneration, self.selectedSemester == selectedSemester else { return }
    if let saved = cached.timetables { timetables = saved }

    do {
      let result = try await timetableUseCase.refreshTimetableList(semester: selectedSemester)

      try Task.checkCancellation()
      guard generation == listGeneration, self.selectedSemester == selectedSemester else { return }
      timetables = result
      succeeded("list")
      TimetableOnboarding.checkForExistingTables(hasTables: !result.isEmpty)
      // Only a successful list response can invalidate a restored selection.
      // A failed/offline refresh must not erase the user's preference.
      if let selectedTimetableID, !result.contains(where: { $0.id == selectedTimetableID }) {
        self.selectedTimetableID = nil
      }
    } catch is CancellationError {
      // ignore
    } catch {
      guard !Task.isCancelled, generation == listGeneration, self.selectedSemester == selectedSemester else { return }
      failed(error, resource: "list")
    }
  }

  func renameTable(title: String) async {
    guard !isReadOnly else { return }
    guard let timetableUseCase,
          let selectedTimetableID
    else { return }

    do {
      try await timetableUseCase.renameTable(id: selectedTimetableID, title: title)

      if let index = timetables.firstIndex(where: { $0.id == selectedTimetableID }) {
        withAnimation(.spring) {
          timetables[index].title = title
        }
      }

      analyticsService?.logEvent(TimetableViewEvent.tableRenamed)
      timetableListTask?.cancel()
      timetableListTask = Task {
        await updateTimetableList()
      }
			WidgetCenter.shared.reloadAllTimelines()
    } catch {
      crashlyticsService?.recordException(error: error)
      alertState = .init(
        title: String(localized: "Unable to rename timetable.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  func deleteTable() async {
    guard !isReadOnly else { return }
    guard let timetableUseCase,
          let selectedTimetableID
    else { return }

    do {
      try await timetableUseCase.deleteTable(id: selectedTimetableID)
      if let index = timetables.firstIndex(where: { $0.id == selectedTimetableID }) {
        timetables.remove(at: index)
      }
      self.selectedTimetableID = nil

      analyticsService?.logEvent(TimetableViewEvent.tableDeleted)
      timetableListTask?.cancel()
      timetableListTask = Task {
        await updateTimetableList()
      }
			WidgetCenter.shared.reloadAllTimelines()
    } catch {
      crashlyticsService?.recordException(error: error)
      alertState = .init(
        title: String(localized: "Unable to delete timetable.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  func createTable() async {
    guard !isReadOnly else { return }
    guard let timetableUseCase,
          let selectedSemester else { return }

    do {
      let creation = try await timetableUseCase.createTable(semester: selectedSemester)
      analyticsService?.logEvent(TimetableViewEvent.tableCreated)
      timetableListTask?.cancel()
      timetableListTask = Task {
        await updateTimetableList()
        selectedTimetableID = creation.id
      }
			WidgetCenter.shared.reloadAllTimelines()
    } catch {
      crashlyticsService?.recordException(error: error)
      alertState = .init(
        title: String(localized: "Unable to create timetable.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  /// Reloads widgets once switching settles, so flicking through timetables
  /// doesn't spend WidgetKit's reload budget on every intermediate selection.
  private func scheduleWidgetReload() {
    widgetReloadTask?.cancel()
    widgetReloadTask = Task {
      try? await Task.sleep(for: .seconds(1))
      guard !Task.isCancelled else { return }
      WidgetCenter.shared.reloadAllTimelines()
    }
  }

  /// Copies the timetable on screen, the Academic Timetable or one of the user's own,
  /// into a new table and selects it.
  func duplicateTable() async {
    guard !isReadOnly else { return }
    guard let timetableUseCase,
          let selectedSemester,
          !isDuplicatingTable else { return }

    isDuplicatingTable = true
    defer { isDuplicatingTable = false }

    do {
      let duplication = if let sourceID = selectedTimetableID {
        try await timetableUseCase.duplicateTable(id: sourceID, semester: selectedSemester, title: duplicateTitle())
      } else {
        try await timetableUseCase.duplicateMyTable(semester: selectedSemester, title: duplicateTitle())
      }
      analyticsService?.logEvent(TimetableViewEvent.tableDuplicated)
      timetableListTask?.cancel()
      timetableListTask = Task {
        await updateTimetableList()
        selectedTimetableID = duplication.id
      }
      WidgetCenter.shared.reloadAllTimelines()

      // The table exists either way; tell the user only when it is incomplete.
      if !duplication.isComplete {
        alertState = .init(
          title: String(localized: "Timetable partially duplicated.", bundle: .module),
          message: String(localized: "Some lectures or activities could not be copied.", bundle: .module)
        )
        isAlertPresented = true
      }
    } catch {
      crashlyticsService?.recordException(error: error)
      alertState = .init(
        title: String(localized: "Unable to duplicate timetable.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  /// A title that does not clash with the semester's existing tables, so repeated
  /// duplicates stay distinguishable in the selector.
  private func duplicateTitle() -> String {
    let source = selectedTimetableID.flatMap { id in timetables.first { $0.id == id } }
    let name = switch source {
    case nil: String(localized: "Academic Timetable", bundle: .module)
    case let table? where table.title.isEmpty: String(localized: "Untitled", bundle: .module)
    case let table?: table.title
    }
    let base = String(localized: "\(name) Copy", bundle: .module)
    let existing = Set(timetables.map(\.title))

    guard existing.contains(base) else { return base }

    var index = 2
    while existing.contains("\(base) \(index)") {
      index += 1
    }
    return "\(base) \(index)"
  }
}
