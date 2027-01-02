import Testing
import Factory
@testable import BuddyDomain
@testable import BuddyFeatureTimetable
import BuddyTestSupport

@MainActor
@Suite(.serialized)
struct FriendsListViewModelTests {
  private let useCase = MockFriendUseCase()

  init() {
    Container.shared.crashlyticsService.register { MockCrashlyticsService() }
    Container.shared.analyticsService.register { MockAnalyticsService() }
    let useCase = useCase
    Container.shared.friendUseCase.register { useCase }
  }

  /// Starts a load whose fetch answers with `result` only once the returned closure runs.
  private func heldLoad(
    _ viewModel: FriendsListViewModel,
    answering result: Result<FriendList, Error>
  ) async -> (task: Task<Void, Never>, release: () -> Void) {
    let (stream, continuation) = AsyncStream<Void>.makeStream()
    useCase.fetchFriendsResult = result
    useCase.fetchFriendsGate = { for await _ in stream { break } }
    let calls = useCase.fetchFriendsCallCount
    let task = Task { await viewModel.load() }
    while useCase.fetchFriendsCallCount == calls { await Task.yield() }
    useCase.fetchFriendsGate = nil
    return (task, { continuation.yield(); continuation.finish() })
  }

  @Test func aRefreshThatAnswersAfterADeleteCantBringTheFriendBack() async {
    let ari = Friend(id: 1, name: "Ari", isFavorite: false, hasScheduleNow: false)
    let bora = Friend(id: 2, name: "Bora", isFavorite: false, hasScheduleNow: false)
    let viewModel = FriendsListViewModel()
    let refresh = await heldLoad(viewModel, answering: .success(FriendList(checkedAt: nil, friends: [ari, bora])))

    useCase.fetchFriendsResult = .success(FriendList(checkedAt: nil, friends: [ari]))
    await viewModel.delete(bora)
    refresh.release()
    await refresh.task.value

    #expect(viewModel.state == .loaded(friends: [ari]))
  }

  @Test func aRefreshThatFailsAfterADeleteKeepsTheNewerList() async {
    let viewModel = FriendsListViewModel()
    let refresh = await heldLoad(viewModel, answering: .failure(NetworkError.noConnection))

    useCase.fetchFriendsResult = .success(FriendList(checkedAt: nil, friends: Friend.mockList))
    await viewModel.delete(Friend.mockList[0])
    refresh.release()
    await refresh.task.value

    guard case .loaded = viewModel.state else {
      Issue.record("Expected the delete's list, got \(viewModel.state)")
      return
    }
  }

  @Test func aListThatCantBeLoadedAgainStaysWithoutTheFriendDeleted() async {
    let ari = Friend(id: 1, name: "Ari", isFavorite: false, hasScheduleNow: false)
    let bora = Friend(id: 2, name: "Bora", isFavorite: false, hasScheduleNow: false)
    let viewModel = FriendsListViewModel()
    useCase.fetchFriendsResult = .success(FriendList(checkedAt: nil, friends: [ari, bora]))
    await viewModel.load()

    useCase.fetchFriendsResult = .failure(NetworkError.noConnection)
    await viewModel.delete(bora)

    #expect(viewModel.state == .loaded(friends: [ari]))
    #expect(!viewModel.isAlertPresented)

    await viewModel.refresh()
    #expect(viewModel.state == .loaded(friends: [ari]))
    #expect(viewModel.isAlertPresented)
  }

  @Test func aSemesterThatCantBeLoadedLeavesTheOneOnScreenSelected() async {
    Container.shared.timetableSharingUseCase.register { nil }
    Container.shared.v2TimetableUseCase.register { nil }
    let spring = FriendTimetableTerm(year: 2026, semester: .spring)
    let autumn = FriendTimetableTerm(year: 2026, semester: .autumn)
    let shown = FriendTimetable(term: autumn, source: .enrolment, timetable: Timetable(id: "autumn", lectures: []))
    useCase.fetchSharedTimetableTermsResult = .success([autumn, spring])
    useCase.sharedTimetables = [autumn: .success(shown), spring: .failure(NetworkError.noConnection)]

    let viewModel = FriendTimetableViewModel(friend: Friend.mockList[0])
    await viewModel.load()
    await viewModel.select(spring)

    #expect(viewModel.state == .loaded(shown))
    #expect(viewModel.selectedTerm == autumn)
    #expect(viewModel.isAlertPresented)
  }
}
