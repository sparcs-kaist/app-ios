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
  func failedReloadKeepsRides() async {
    let rides = Rides()
    Container.shared.taxiRoomRepository.register { rides }
    Container.shared.userUseCase.register { MockUserUseCase() }
    Container.shared.taxiUnreadStore.register { nil }
    defer {
      Container.shared.taxiRoomRepository.reset()
      Container.shared.userUseCase.reset()
      Container.shared.taxiUnreadStore.reset()
    }

    let viewModel = TaxiChatListViewModel()
    rides.error = NetworkError.noConnection
    await viewModel.fetchData()
    #expect(viewModel.state.isError)
    #expect(!viewModel.isAlertPresented)

    rides.error = nil
    await viewModel.fetchData()
    #expect(viewModel.hasContent)

    rides.error = NetworkError.noConnection
    await viewModel.fetchData()
    #expect(viewModel.hasContent)
    #expect(viewModel.isAlertPresented)
    #expect(viewModel.alertState?.retry != nil)
  }

  private final class Rides: TaxiRoomRepositoryProtocol, @unchecked Sendable {
    var error: Error?

    func fetchMyRooms() async throws -> (onGoing: [TaxiRoom], done: [TaxiRoom]) {
      if let error { throw error }
      return ([.mock], [])
    }

    func fetchRooms() async throws -> [TaxiRoom] { [] }
    func fetchLocations() async throws -> [TaxiLocation] { [] }
    func createRoom(with: TaxiCreateRoom) async throws -> TaxiRoom { .mock }
    func joinRoom(id: String) async throws -> TaxiRoom { .mock }
    func leaveRoom(id: String) async throws -> TaxiRoom { .mock }
    func getRoom(id: String) async throws -> TaxiRoom { .mock }
    func getPublicRoom(id: String) async throws -> TaxiRoom { .mock }
    func commitSettlement(id: String, settlementAmount: Int) async throws -> TaxiRoom { .mock }
    func commitPayment(id: String) async throws -> TaxiRoom { .mock }
    func updateArrival(id: String, isArrived: Bool) async throws -> TaxiRoom { .mock }
    func updateCarrier(id: String, hasCarrier: Bool) async throws -> TaxiRoom { .mock }
  }
}
