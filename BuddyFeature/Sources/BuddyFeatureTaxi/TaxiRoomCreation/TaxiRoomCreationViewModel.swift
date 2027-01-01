//
//  TaxiRoomCreationViewModel.swift
//  soap
//
//  Created by 하정우 on 10/27/25.
//

import Foundation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiRoomCreationViewModel")

@MainActor
@Observable
class TaxiRoomCreationViewModel {
  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.taxiRoomUseCase) private var taxiRoomUseCase: TaxiRoomUseCaseProtocol?
  @ObservationIgnored @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?

  // MARK: - Properties
  var blockStatus: TaxiRoomBlockStatus = .allow

  var hasCheckFailed: Bool {
    if case .error = blockStatus { true } else { false }
  }
  
  // MARK: - Functions
  func fetchBlockStatus() async {
    guard let taxiRoomUseCase else { return }

    // The check reads your stored details, so without them it would fail every time.
    if await userUseCase?.taxiUser == nil { try? await userUseCase?.fetchTaxiUser() }
    self.blockStatus = await taxiRoomUseCase.isBlocked()
  }

  /// The drive between two places; nil where the map doesn't reach, or can't be had.
  func fetchRoute(from source: TaxiLocation, to destination: TaxiLocation) async -> CampusRoute? {
    do {
      return try await campusMapRepository?.fetchDrive(from: source.point, to: destination.point)
    } catch {
      logger.error("No route: \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }
}
