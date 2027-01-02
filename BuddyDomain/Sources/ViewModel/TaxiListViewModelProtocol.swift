//
//  TaxiListViewModelProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 12/07/2025.
//

import Foundation

@MainActor
public protocol TaxiListViewModelProtocol: Observable {
  // MARK: - ViewModel Properties
  var state: TaxiListViewState { get }
  var alertState: AlertState? { get set }
  var isAlertPresented: Bool { get set }
  var week: [Date] { get }
  var rooms: [TaxiRoom] { get }
  var locations: [TaxiLocation] { get }

  // MARK: - View Properties
  var source: TaxiLocation? { get set }
  var destination: TaxiLocation? { get set }
  var selectedDate: Date { get set }

  var roomDepartureTime: Date { get set }
  var roomCapacity: Int { get set }
  var hasCarrier: Bool { get set }

  // MARK: - Functions
  /// Loads the rides, quietly keeping the ones shown if that fails.
  func fetchData() async
  /// Loads the rides again because you asked, and says so if that fails.
  func refresh() async
  /// Creates a group, throwing only if it wasn't created, so that trying again can't make a second
  /// one. Returns whether everything about it was saved: false if your luggage wasn't.
  func createRoom(title: String) async throws -> Bool
}
