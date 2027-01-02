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

  // MARK: - Helpers

  private func makeViewModel() async -> TaxiChatViewModel {
    let useCase = useCase
    Container.shared.taxiChatUseCase.register { useCase }
    Container.shared.userUseCase.register { MockUserUseCase() }
    Container.shared.taxiRoomRepository.register { nil }
    Container.shared.taxiUnreadStore.register { nil }

    let viewModel = TaxiChatViewModel(room: .mock)
    await viewModel.setup()
    return viewModel
  }

  private func tearDown() {
    Container.shared.taxiChatUseCase.reset()
    Container.shared.userUseCase.reset()
    Container.shared.taxiRoomRepository.reset()
    Container.shared.taxiUnreadStore.reset()
  }

  private func chat(roomID: String) -> TaxiChat {
    TaxiChat(
      roomID: roomID,
      type: .text,
      authorID: "rider",
      authorName: "Rider",
      authorProfileURL: nil,
      authorIsWithdrew: false,
      content: "hi",
      time: Date(),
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
