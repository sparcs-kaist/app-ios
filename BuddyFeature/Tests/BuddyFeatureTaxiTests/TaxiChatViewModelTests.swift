//
//  TaxiChatViewModelTests.swift
//  BuddyFeature
//

import Testing
import Foundation
import Factory
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureTaxi

@Suite("TaxiChatViewModel Tests", .serialized)
@MainActor
struct TaxiChatViewModelTests {
  private let useCase = MockTaxiChatUseCase()

  @Test("Chats that can't be loaded show the error, and trying again shows the chats")
  func firstLoadFails() async {
    let viewModel = await makeViewModel()
    defer { tearDown() }

    useCase.fetchInitialChatsError = NetworkError.noConnection
    await viewModel.fetchInitialChats()
    #expect(viewModel.state == .error(message: NetworkError.noConnection.localizedDescription))
    #expect(!viewModel.isAlertPresented)

    useCase.fetchInitialChatsError = nil
    await viewModel.fetchInitialChats()
    #expect(viewModel.state == .loading)

    useCase.deliver([chat(roomID: viewModel.room.id)])
    #expect(await eventually { viewModel.state == .loaded })
    #expect(viewModel.hasContent)
  }

  @Test("Chats already on screen stay there when loading fails")
  func failureKeepsChats() async {
    let viewModel = await makeViewModel()
    defer { tearDown() }

    useCase.deliver([chat(roomID: viewModel.room.id)])
    #expect(await eventually { viewModel.state == .loaded })

    useCase.fetchInitialChatsError = NetworkError.timeout
    await viewModel.fetchInitialChats()
    #expect(viewModel.state == .loaded)
    #expect(viewModel.isAlertPresented)

    useCase.fetchInitialChatsError = nil
    await viewModel.alertState?.retry?()
    #expect(useCase.fetchInitialChatsCallCount == 2)
  }

  @Test("A chat in another ride doesn't clear the error")
  func anotherRidesChat() async {
    let viewModel = await makeViewModel()
    defer { tearDown() }

    useCase.fetchInitialChatsError = NetworkError.timeout
    await viewModel.fetchInitialChats()

    useCase.deliver([chat(roomID: "another-ride")])
    #expect(await !eventually(within: .milliseconds(200)) { viewModel.state == .loaded })
  }

  @Test("An account that couldn't be sent with the settlement can be sent again by itself")
  func accountIsSentAgain() async {
    let user = TaxiUser.mock
    let users = MockUserUseCase()
    users.taxiUser = user
    let rides = MockTaxiRoomRepository()
    rides.room = settledRoom(requestedBy: user)
    let viewModel = await makeViewModel(users: users, rides: rides)
    defer { tearDown() }

    useCase.sendChatError = NetworkError.timeout
    viewModel.commitSettlement(settlementAmount: 10_000)
    #expect(await eventually { viewModel.isAlertPresented })
    #expect(viewModel.isSendBankAccountAvailable)

    useCase.sendChatError = nil
    await viewModel.alertState?.retry?()
    #expect(useCase.sentChats == [user.account])

    useCase.deliver([chat(roomID: viewModel.room.id, type: .account, authorID: user.oid)])
    #expect(await eventually { !viewModel.isSendBankAccountAvailable })
  }

  @Test("Older chats stop being asked for once there are none, and after a failure until asked again")
  func olderChats() async {
    let viewModel = await makeViewModel()
    defer { tearDown() }

    // Nothing to go before yet.
    await viewModel.loadOlderChats()
    #expect(useCase.fetchOlderChatsCallCount == 0)

    useCase.deliver([chat(roomID: viewModel.room.id)])
    #expect(await eventually { viewModel.state == .loaded })

    useCase.olderChatsResults = [.success(true), .failure(NetworkError.timeout), .success(false)]
    await viewModel.loadOlderChats()
    await viewModel.loadOlderChats()
    #expect(viewModel.hasOlderChatsFailed)
    await viewModel.loadOlderChats()
    #expect(useCase.fetchOlderChatsCallCount == 2)

    await viewModel.retryOlderChats()
    #expect(!viewModel.hasOlderChatsFailed)
    await viewModel.loadOlderChats()
    #expect(useCase.fetchOlderChatsCallCount == 3)
  }

  @Test("An account sent before the chats shown is looked for, and not offered to be sent again meanwhile")
  func accountInOlderChats() async {
    let viewModel = await makeSettledViewModel()
    defer { tearDown() }
    let latest = chat(roomID: viewModel.room.id)
    let account = chat(roomID: viewModel.room.id, type: .account, authorID: TaxiUser.mock.oid)

    var wasOffered = false
    useCase.olderChatsResults = [.success(true), .success(true)]
    useCase.onFetchOlderChats = { [useCase] in
      wasOffered = wasOffered || viewModel.isSendBankAccountAvailable
      if useCase.fetchOlderChatsCallCount == 2 {
        useCase.deliver([account, latest])
        _ = await eventually { viewModel.account != nil }
      }
    }
    useCase.deliver([latest])

    #expect(await eventually { viewModel.account == account.content })
    #expect(!wasOffered)
    #expect(!viewModel.isSendBankAccountAvailable)
    #expect(useCase.fetchOlderChatsCallCount == 2)
  }

  @Test("An account isn't looked for before the settlement it goes with")
  func accountNeverSent() async {
    let viewModel = await makeSettledViewModel()
    defer { tearDown() }

    useCase.olderChatsResults = [.success(true)]
    useCase.deliver([chat(roomID: viewModel.room.id, type: .settlement, authorID: TaxiUser.mock.oid)])

    #expect(await eventually { viewModel.isSendBankAccountAvailable })
    #expect(viewModel.account == nil)
    #expect(!viewModel.isAccountUnknown)
    #expect(useCase.fetchOlderChatsCallCount == 0)
  }

  @Test("An account that can't be looked for stays unknown until older chats are asked for again")
  func accountSearchFails() async {
    let viewModel = await makeSettledViewModel()
    defer { tearDown() }

    useCase.olderChatsResults = [.failure(NetworkError.timeout), .success(true), .success(false)]
    useCase.deliver([chat(roomID: viewModel.room.id)])
    #expect(await eventually { viewModel.hasOlderChatsFailed })
    #expect(viewModel.isAccountUnknown)
    #expect(!viewModel.isSendBankAccountAvailable)

    // Another chat arriving doesn't ask again by itself.
    useCase.deliver([chat(roomID: viewModel.room.id), chat(roomID: viewModel.room.id)])
    #expect(await !eventually(within: .milliseconds(200)) { useCase.fetchOlderChatsCallCount > 1 })

    await viewModel.retryOlderChats()
    #expect(useCase.fetchOlderChatsCallCount == 3)
    #expect(!viewModel.isAccountUnknown)
    #expect(viewModel.isSendBankAccountAvailable)
  }

  // MARK: - Helpers

  /// The chat of a ride whose money the signed-in user has asked for.
  private func makeSettledViewModel() async -> TaxiChatViewModel {
    let user = TaxiUser.mock
    let users = MockUserUseCase()
    users.taxiUser = user
    let rides = MockTaxiRoomRepository()
    rides.room = settledRoom(requestedBy: user)
    return await makeViewModel(users: users, rides: rides)
  }

  private func settledRoom(requestedBy user: TaxiUser) -> TaxiRoom {
    let room = TaxiRoom.mock
    return TaxiRoom(
      id: room.id, title: room.title, source: room.source, destination: room.destination,
      departAt: room.departAt,
      participants: [
        TaxiParticipant(
          id: user.oid, name: user.name, nickname: user.nickname, profileImageURL: nil, withdraw: false,
          badge: false, isSettlement: .requestedSettlement, isArrived: true, hasCarrier: false, readAt: Date()
        )
      ],
      madeAt: room.madeAt, capacity: room.capacity, settlementTotal: 1, isDeparted: true, isOver: false
    )
  }

  private func makeViewModel(
    users: MockUserUseCase = MockUserUseCase(),
    rides: MockTaxiRoomRepository? = nil
  ) async -> TaxiChatViewModel {
    let useCase = useCase
    Container.shared.taxiChatUseCase.register { useCase }
    Container.shared.userUseCase.register { users }
    Container.shared.taxiRoomRepository.register { rides }
    Container.shared.taxiUnreadStore.register { nil }

    let viewModel = TaxiChatViewModel(room: rides?.room ?? .mock)
    await viewModel.setup()
    return viewModel
  }

  private func tearDown() {
    Container.shared.taxiChatUseCase.reset()
    Container.shared.userUseCase.reset()
    Container.shared.taxiRoomRepository.reset()
    Container.shared.taxiUnreadStore.reset()
  }

  private func chat(
    roomID: String,
    type: TaxiChat.ChatType = .text,
    authorID: String = "rider",
    time: Date = Date()
  ) -> TaxiChat {
    TaxiChat(
      roomID: roomID,
      type: type,
      authorID: authorID,
      authorName: "Rider",
      authorProfileURL: nil,
      authorIsWithdrew: false,
      content: "hi",
      time: time,
      isValid: true,
      inOutNames: nil
    )
  }

  private func eventually(within limit: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + limit
    while !condition() {
      guard ContinuousClock.now < deadline else { return false }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return true
  }
}
