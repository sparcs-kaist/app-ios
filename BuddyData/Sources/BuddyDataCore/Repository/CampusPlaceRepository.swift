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
  private let cacheURL: URL?

  /// - Parameter cacheURL: Where the last place list is kept; `nil` keeps none. Defaults to a file
  ///   in Caches, which the system may clear when space runs low.
  public init(provider: MoyaProvider<CampusLocationTarget>, cacheURL: URL? = CampusPlaceRepository.defaultCacheURL) {
    self.provider = provider
    self.cacheURL = cacheURL
  }

  public static let defaultCacheURL: URL? = FileManager.default
    .urls(for: .cachesDirectory, in: .userDomainMask).first?
    .appendingPathComponent("campus-locations.json")

  public func fetchPlaces() async throws -> [CampusPlace] {
    let response = try await provider.request(.fetchLocations)
    let places = try CampusLocationSummaryDTO.places(from: response.data)
    // Keeps the body as the server sent it, so the cache is read with the same mapping.
    if let cacheURL {
      try? response.data.write(to: cacheURL, options: .atomic)
    }
    return places
  }

  public func cachedPlaces() async -> [CampusPlace]? {
    guard let cacheURL, let data = try? Data(contentsOf: cacheURL) else { return nil }
    return try? CampusLocationSummaryDTO.places(from: data)
  }

  public func fetchDetails(of place: CampusPlace) async throws -> CampusPlace {
    guard let locationID = place.locationID else { return place }
    let response = try await provider.request(.fetchLocation(id: locationID))
    return try response.map(CampusLocationDetailDTO.self).merged(into: place)
  }
}
