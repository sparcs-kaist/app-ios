//
//  TaxiPreviewViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 13/07/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiPreviewViewModel")

@MainActor
@Observable
class TaxiPreviewViewModel {
  // MARK: - Properties
  var taxiUser: TaxiUser?
  var blockStatus: TaxiRoomBlockStatus = .allow

  // MARK: - Dependencies
  @ObservationIgnored @Injected(
    \.taxiRoomRepository
  ) private var taxiRoomRepository: TaxiRoomRepositoryProtocol?
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  @ObservationIgnored @Injected(\.taxiRoomUseCase) private var taxiRoomUseCase: TaxiRoomUseCaseProtocol?
  @ObservationIgnored @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  //MARK: - Initialiser
  init() {
    Task {
      await fetchTaxiUser()
      await fetchBlockStatus()
    }
  }
  
  func isJoined(participants: [TaxiParticipant]) -> Bool {
    return participants.first(where: { $0.id == taxiUser?.oid }) != nil
  }

  /// The drive between the room's ends; nil where the map doesn't reach, or can't be had.
  func fetchRoute(for room: TaxiRoom) async -> CampusRoute? {
    do {
      return try await campusMapRepository?.fetchDrive(from: room.source.point, to: room.destination.point)
    } catch {
      logger.error("No route: \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }

  /// Joins the room and returns it as the server has it now, with you among its riders.
  func joinRoom(id: String) async throws -> TaxiRoom? {
    guard let taxiRoomRepository else { return nil }
    return try await taxiRoomRepository.joinRoom(id: id)
  }

  /// Whether it couldn't be told if you may join.
  var hasCheckFailed: Bool {
    if case .error = blockStatus { true } else { false }
  }

  func retryCheck() async {
    if taxiUser == nil { try? await userUseCase?.fetchTaxiUser() }
    await fetchTaxiUser()
    await fetchBlockStatus()
  }

  private func fetchTaxiUser() async {
    guard let userUseCase else { return }

    self.taxiUser = await userUseCase.taxiUser
  }
  
  private func fetchBlockStatus() async {
    guard let taxiRoomUseCase else { return }
    
    self.blockStatus = await taxiRoomUseCase.isBlocked()
  }
}
