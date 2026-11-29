//
//  CampusPlaceRepositoryProtocol.swift
//  BuddyDomain
//
//  Created by 하정우 on 11/29/26.
//

import Foundation

public protocol CampusPlaceRepositoryProtocol: Sendable {
  /// Every place shown on the Campus map, facilities included.
  func fetchPlaces() async throws -> [CampusPlace]
  /// The places from the last successful `fetchPlaces()`, kept on the device; `nil` if there are none.
  func cachedPlaces() async -> [CampusPlace]?
  /// Fills in what the list leaves out (keywords and the extra notes) for a place from `fetchPlaces()`.
  func fetchDetails(of place: CampusPlace) async throws -> CampusPlace
}
