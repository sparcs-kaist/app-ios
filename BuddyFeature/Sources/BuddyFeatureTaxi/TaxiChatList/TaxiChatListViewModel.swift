//
//  TaxiChatListViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 13/07/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiChatListViewModel")

@Observable
class TaxiChatListViewModel: TaxiChatListViewModelProtocol, ContentLoading {
  // MARK: - ViewModel Properties
  var state: TaxiChatListViewState = .loading
  var alertState: AlertState?
  var isAlertPresented: Bool = false
  var hasContent: Bool {
    if case .loaded = state { true } else { false }
  }
  var onGoingRooms: [TaxiRoom] = []
  var doneRooms: [TaxiRoom] = []
  var taxiUser: TaxiUser?

  // MARK: - Dependency
  @ObservationIgnored @Injected(
    \.taxiRoomRepository
  ) private var taxiRoomRepository: TaxiRoomRepositoryProtocol?
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  @ObservationIgnored @Injected(\.taxiUnreadStore) private var taxiUnreadStore: TaxiUnreadStoreProtocol?

  var unreadCounts: [String: Int] { taxiUnreadStore?.counts ?? [:] }
  var totalUnreadCount: Int { taxiUnreadStore?.totalCount ?? 0 }

  // MARK: - Initialiser
  init() {
    Task {
      await fetchTaxiUser()
    }
  }

  // MARK: - Functions
  func fetchData() async {
    guard let taxiRoomRepository else { return }
    
    await load(
      failureTitle: String(localized: "Unable to Load Chats", bundle: .module),
      retry: { [weak self] in await self?.fetchData() }
    ) {
      do {
        (onGoingRooms, doneRooms) = try await taxiRoomRepository.fetchMyRooms()
        withAnimation(.spring) {
          state = .loaded(onGoing: onGoingRooms, done: doneRooms)
        }
      } catch {
        logger.error("Failed to load taxi rooms: \(error.localizedDescription, privacy: .public)")
        throw error
      }
    }
  }

  private func fetchTaxiUser() async {
    guard let userUseCase else { return }
    
    self.taxiUser = await userUseCase.taxiUser
  }
}
