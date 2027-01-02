//
//  MockTaxiRoomRepository.swift
//  BuddyFeature
//

import BuddyDomain

final class MockTaxiRoomRepository: TaxiRoomRepositoryProtocol, @unchecked Sendable {
  var fetchError: Error?
  var updateCarrierError: Error?
  var createCount = 0
  /// What changing the room, such as requesting settlement, returns.
  var room = TaxiRoom.mock

  func fetchMyRooms() async throws -> (onGoing: [TaxiRoom], done: [TaxiRoom]) {
    if let fetchError { throw fetchError }
    return ([room], [])
  }

  func createRoom(with: TaxiCreateRoom) async throws -> TaxiRoom {
    createCount += 1
    return room
  }

  func updateCarrier(id: String, hasCarrier: Bool) async throws -> TaxiRoom {
    if let updateCarrierError { throw updateCarrierError }
    return room
  }

  func fetchRooms() async throws -> [TaxiRoom] { [] }
  func fetchLocations() async throws -> [TaxiLocation] { [] }
  func joinRoom(id: String) async throws -> TaxiRoom { room }
  func leaveRoom(id: String) async throws -> TaxiRoom { room }
  func getRoom(id: String) async throws -> TaxiRoom { room }
  func getPublicRoom(id: String) async throws -> TaxiRoom { room }
  func commitSettlement(id: String, settlementAmount: Int) async throws -> TaxiRoom { room }
  func commitPayment(id: String) async throws -> TaxiRoom { room }
  func updateArrival(id: String, isArrived: Bool) async throws -> TaxiRoom { room }
}
