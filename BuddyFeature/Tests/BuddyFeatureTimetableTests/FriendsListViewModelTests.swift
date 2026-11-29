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

    #expect(viewModel.viewState == .loaded(friends: [ari]))
  }

  @Test func aRefreshThatFailsAfterADeleteKeepsTheNewerList() async {
    let viewModel = FriendsListViewModel()
    let refresh = await heldLoad(viewModel, answering: .failure(NetworkError.noConnection))

    useCase.fetchFriendsResult = .success(FriendList(checkedAt: nil, friends: Friend.mockList))
    await viewModel.delete(Friend.mockList[0])
    refresh.release()
    await refresh.task.value

    guard case .loaded = viewModel.viewState else {
      Issue.record("Expected the delete's list, got \(viewModel.viewState)")
      return
    }
  }
}
