//
//  TaxiChatListViewModelTests.swift
//  BuddyFeature
//

import Testing
import Factory
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureTaxi

// Inside the chat's suite, which also registers on the shared container, so the two don't overlap.
extension TaxiChatViewModelTests {
  @Test("Your rides stay on screen when loading them again fails")
  func failedReloadKeepsMockTaxiRoomRepository() async {
    let rides = MockTaxiRoomRepository()
    Container.shared.taxiRoomRepository.register { rides }
    Container.shared.userUseCase.register { MockUserUseCase() }
    Container.shared.taxiUnreadStore.register { nil }
    defer {
      Container.shared.taxiRoomRepository.reset()
      Container.shared.userUseCase.reset()
      Container.shared.taxiUnreadStore.reset()
    }

    let viewModel = TaxiChatListViewModel()
    rides.fetchError = NetworkError.noConnection
    await viewModel.fetchData()
    #expect(viewModel.state.isError)
    #expect(!viewModel.isAlertPresented)

    rides.fetchError = nil
    await viewModel.fetchData()
    #expect(viewModel.hasContent)

    rides.fetchError = NetworkError.noConnection
    await viewModel.fetchData()
    #expect(viewModel.hasContent)
    #expect(viewModel.isAlertPresented)
    #expect(viewModel.alertState?.retry != nil)
  }
}
