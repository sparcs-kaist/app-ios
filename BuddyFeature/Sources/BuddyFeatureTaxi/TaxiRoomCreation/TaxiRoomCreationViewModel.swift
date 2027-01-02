//
//  TaxiRoomCreationViewModel.swift
//  soap
//
//  Created by 하정우 on 10/27/25.
//

import Foundation
import Factory
import BuddyDomain

@MainActor
@Observable
class TaxiRoomCreationViewModel {
  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.taxiRoomUseCase) private var taxiRoomUseCase: TaxiRoomUseCaseProtocol?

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
}
