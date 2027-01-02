//
//  CampusPlaceDetails.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// What a place's own page adds to its entry in the list of places.
public struct CampusPlaceDetails: Hashable, Sendable {
  public let keywords: [String]
  public let summary: String?
  public let openingHours: OpeningHours?
  public let hoursNote: String?
  public let phoneNumber: String?
  public let website: URL?
  public let menu: RestaurantMenu?

  public init(
    keywords: [String] = [],
    summary: String? = nil,
    openingHours: OpeningHours? = nil,
    hoursNote: String? = nil,
    phoneNumber: String? = nil,
    website: URL? = nil,
    menu: RestaurantMenu? = nil
  ) {
    self.keywords = keywords
    self.summary = summary
    self.openingHours = openingHours
    self.hoursNote = hoursNote
    self.phoneNumber = phoneNumber
    self.website = website
    self.menu = menu
  }
}

public extension CampusPlace {
  func adding(_ details: CampusPlaceDetails) -> CampusPlace {
    CampusPlace(
      id: id, code: code, name: name, nameKo: nameKo,
      customSubtitle: customSubtitle, customSubtitleKo: customSubtitleKo, category: category,
      latitude: latitude, longitude: longitude,
      buildingID: buildingID, buildingCode: buildingCode, cafeteriaID: cafeteriaID, priority: priority,
      keywords: details.keywords, ratingDistribution: ratingDistribution, summary: details.summary ?? summary,
      openingHours: details.openingHours, hoursNote: details.hoursNote,
      phoneNumber: details.phoneNumber ?? phoneNumber, website: details.website ?? website, floor: floor
    )
  }
}
