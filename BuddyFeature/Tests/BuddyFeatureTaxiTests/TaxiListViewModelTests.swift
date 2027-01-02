//
//  TaxiListViewModelTests.swift
//  BuddyFeature
//

import Testing
import Foundation
import Factory
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureTaxi

// Inside the chat's suite, which also registers on the shared container, so the two don't overlap.
extension TaxiChatViewModelTests {
  @Test("A group whose luggage couldn't be saved still counts as created")
  func luggageFailureIsNotACreationFailure() async throws {
    let rides = MockTaxiRoomRepository()
    rides.updateCarrierError = NetworkError.timeout
    Container.shared.taxiRoomRepository.register { rides }
    Container.shared.taxiLocationUseCase.register { nil }
    defer {
      Container.shared.taxiRoomRepository.reset()
      Container.shared.taxiLocationUseCase.reset()
    }

    let viewModel = TaxiListViewModel()
    viewModel.source = TaxiLocation.mockList[0]
    viewModel.destination = TaxiLocation.mockList[1]

    viewModel.hasCarrier = true
    #expect(try await viewModel.createRoom(title: "ride") == false)
    viewModel.hasCarrier = false
    #expect(try await viewModel.createRoom(title: "ride"))
    #expect(rides.createCount == 2)
  }
}
