//
//  CampusPlaceRepository.swift
//  BuddyDataCore
//
//  Created by 하정우 on 11/29/26.
//

import Foundation
import BuddyDomain
@preconcurrency import Moya

public actor CampusPlaceRepository: CampusPlaceRepositoryProtocol {
  private let provider: MoyaProvider<CampusLocationTarget>

  public init(provider: MoyaProvider<CampusLocationTarget>) {
    self.provider = provider
  }

  public func fetchPlaces() async throws -> [CampusPlace] {
    let response = try await provider.request(.fetchLocations)
    let locations = try response.map([CampusLocationSummaryDTO].self)
    let codesByID = Dictionary(
      locations.compactMap { location in location.mapCode.map { (location.id, $0) } },
      uniquingKeysWith: { first, _ in first }
    )
    return locations.compactMap { $0.toModel(codesByID: codesByID) }
  }

  public func fetchDetails(of place: CampusPlace) async throws -> CampusPlace {
    guard let locationID = place.locationID else { return place }
    let response = try await provider.request(.fetchLocation(id: locationID))
    return try response.map(CampusLocationDetailDTO.self).merged(into: place)
  }
}
