import Testing
import Observation
import Factory
@testable import BuddyDomain
@testable import BuddyFeatureTimetable
import BuddyTestSupport

@MainActor
@Suite(.serialized)
struct TimetableSharingViewModelTests {
  private let useCase = PreviewUseCase()

  init() {
    Container.shared.crashlyticsService.register { MockCrashlyticsService() }
    Container.shared.analyticsService.register { MockAnalyticsService() }
    let useCase = useCase
    Container.shared.v2TimetableUseCase.register { useCase }
    // Previews don't need it.
    Container.shared.timetableSharingUseCase.register { nil }
  }

  @Test func aPreviewThatCouldntLoadIsFetchedAgainNextTime() async {
    let viewModel = TimetableSharingViewModel()
    useCase.tableError = NetworkError.noConnection
    await viewModel.loadPreview(of: 9, in: .mock)
    #expect(viewModel.preview(of: 9, in: .mock)?.lectures.isEmpty == true)

    useCase.tableError = nil
    await viewModel.loadPreview(of: 9, in: .mock)

    #expect(viewModel.preview(of: 9, in: .mock)?.id == "9")
    #expect(useCase.tableRequests == 2)
  }

  @Test func aLoadedPreviewIsFetchedOnce() async {
    let viewModel = TimetableSharingViewModel()
    await viewModel.loadPreview(of: 9, in: .mock)
    await viewModel.loadPreview(of: 9, in: .mock)

    #expect(useCase.tableRequests == 1)
  }

  @Test func aReloadNobodyAskedForFailsQuietly() async {
    let sharing = SharingUseCase()
    Container.shared.timetableSharingUseCase.register { sharing }
    defer { Container.shared.timetableSharingUseCase.register { nil } }
    let viewModel = TimetableSharingViewModel()
    await viewModel.load()
    #expect(viewModel.state == .loaded)

    // As on going back from a semester.
    sharing.termsError = NetworkError.noConnection
    await viewModel.load()
    #expect(viewModel.state == .loaded)
    #expect(!viewModel.isAlertPresented)

    await viewModel.refresh()
    #expect(viewModel.state == .loaded)
    #expect(viewModel.isAlertPresented)
  }
}

private final class SharingUseCase: TimetableSharingUseCaseProtocol, @unchecked Sendable {
  var termsError: Error?

  func fetchSharableTerms() async throws -> Set<FriendTimetableTerm> {
    if let termsError { throw termsError }
    return []
  }
  func fetchSharing(semester: Semester) async throws -> TimetableSharing { throw NetworkError.notFound }
  func fetchSharedTimetable(term: FriendTimetableTerm) async throws -> Timetable { throw NetworkError.notFound }
  func share(timetableID: Int?, semester: Semester) async throws { }
}

@MainActor @Observable
private final class PreviewUseCase: TimetableUseCaseProtocol {
  var tableError: Error?
  var tableRequests = 0

  func cachedState(semester: Semester?, timetableID: Int?) async -> TimetableCachedState { TimetableCachedState() }
  func getSemesters() async throws -> [Semester] { [] }
  func getCurrentSemesters() async throws -> Semester { .mock }
  func getTimetableList(semester: Semester) async throws -> [TimetableSummary] { [] }
  func getTable(id: Int) async throws -> Timetable {
    tableRequests += 1
    if let tableError { throw tableError }
    return .init(id: String(id), lectures: [])
  }
  func getMyTable(semester: Semester) async throws -> Timetable { .init(id: "my", lectures: []) }
  func refreshTable(id: Int) async throws -> Timetable { try await getTable(id: id) }
  func deleteTable(id: Int) async throws { }
  func renameTable(id: Int, title: String) async throws { }
  func createTable(semester: Semester) async throws -> TableCreation { throw NetworkError.notFound }
  func duplicateMyTable(semester: Semester, title: String) async throws -> TableDuplication { throw NetworkError.notFound }
  func duplicateTable(id: Int, semester: Semester, title: String) async throws -> TableDuplication { throw NetworkError.notFound }
  func addLecture(timetableID: Int, lectureID: Int) async throws -> Timetable { throw NetworkError.notFound }
  func deleteLecture(timetableID: Int, lectureID: Int) async throws -> Timetable { throw NetworkError.notFound }
  func applyChanges(timetableID: Int, changes: [TimetableItemChange]) async throws -> Timetable { throw NetworkError.notFound }
  func saveActivity(timetableID: Int, activityID: Int?, draft: TimetableActivityDraft) async throws -> Timetable { throw NetworkError.notFound }
  func deleteActivity(timetableID: Int, activityID: Int) async throws -> Timetable { throw NetworkError.notFound }
}
