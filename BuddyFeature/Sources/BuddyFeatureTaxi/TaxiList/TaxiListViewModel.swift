//
//  TaxiListViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 12/07/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiListViewModel")

@MainActor
@Observable
public class TaxiListViewModel: TaxiListViewModelProtocol, ContentLoading {
  // MARK: - ViewModel Properties
  public var state: TaxiListViewState = .loading
  public var alertState: AlertState?
  public var isAlertPresented: Bool = false
  public var hasContent: Bool {
    if case .loaded = state { true } else { false }
  }
  public var week: [Date] {
    let calendar = Calendar.current
    return (0..<7).compactMap {
      calendar.date(byAdding: .day, value: $0, to: Date())
    }
  }
  public var rooms: [TaxiRoom] = []
  public var locations: [TaxiLocation] = []

  // MARK: - View Properties
  public var source: TaxiLocation?
  public var destination: TaxiLocation?
  public var selectedDate: Date = Date()

  // Room Creation
  public var roomDepartureTime: Date = Date().ceilToNextTenMinutes()
  public var roomCapacity: Int = 4
  public var hasCarrier: Bool = false

  public init() { }

  // MARK: - Dependency
  @ObservationIgnored @Injected(\.taxiRoomRepository) private var taxiRoomRepository: TaxiRoomRepositoryProtocol?
  @ObservationIgnored @Injected(\.taxiLocationUseCase) private var taxiLocationUseCase: TaxiLocationUseCaseProtocol?

  // MARK: - Functions
  public func fetchData() async {
    await fetchData(alerts: false)
  }

  public func refresh() async {
    await fetchData(alerts: true)
  }

  private func fetchData(alerts: Bool) async {
    guard let taxiRoomRepository, let taxiLocationUseCase else { return }

    await load(
      failureTitle: String(localized: "Unable to Load Rides", bundle: .module),
      alerts: alerts,
      retry: { [weak self] in await self?.refresh() }
    ) {
      do {
        // Rooms and locations are independent, so fetch them concurrently.
        async let fetchedRooms = taxiRoomRepository.fetchRooms()
        async let fetchedLocations: Void = taxiLocationUseCase.fetchLocations()

        self.rooms = try await fetchedRooms
        try await fetchedLocations
        self.locations = await taxiLocationUseCase.locations

        withAnimation(.spring) {
          if rooms.isEmpty {
            state = .empty
            return
          }

          state = .loaded(rooms: rooms, locations: self.locations)
        }
      } catch {
        logger.error("Failed to load taxi rooms: \(error.localizedDescription, privacy: .public)")
        throw error
      }
    }
  }

  public func createRoom(title: String) async throws -> Bool {
    guard let taxiRoomRepository else { throw NetworkError.notFound }

    // Safely capture values before any suspension
    guard let source = source, let destination = destination else { throw NetworkError.notFound }
    let departureTime = roomDepartureTime
    let capacity = roomCapacity

    let requestModel = TaxiCreateRoom(
      title: title,
      source: source,
      destination: destination,
      departureTime: departureTime,
      capacity: capacity
    )

    let room = try await taxiRoomRepository.createRoom(with: requestModel)

    // A new group starts without luggage.
    guard hasCarrier else { return true }
    do {
      _ = try await taxiRoomRepository.updateCarrier(id: room.id, hasCarrier: true)
      return true
    } catch {
      logger.error("Failed to save luggage for a new room: \(error.localizedDescription, privacy: .public)")
      return false
    }
  }
}
