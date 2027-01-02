//
//  CampusPlace.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation

/// A point of interest on the KAIST campus map: a building, a facility inside one, or an OLEV stop.
///
/// Shaped after `LocationDetailResponse` in sparcsapp-back (`/v1/locations/{id}`), with the
/// presentation fields the map needs (summary, phone, website) that the backend keeps in `notes`.
public struct CampusPlace: Identifiable, Hashable, Sendable {
  public let id: String
  /// Campus map code such as `E11` or `N11`. Facilities inside a building have none.
  public let code: String?
  public let name: String
  public let nameKo: String
  /// What to call the place instead of its category, such as "Mexican Restaurant"; most have none.
  /// Either language can be missing on its own.
  public let customSubtitle: String?
  public let customSubtitleKo: String?
  public let category: CampusPlaceCategory
  public let latitude: Double
  public let longitude: Double
  /// Code of the building a facility sits in, e.g. `N11` for the restaurants in the cafeteria.
  public let buildingCode: String?
  /// ID of that building.
  public let buildingID: String?
  /// The backend's name for the cafeteria this place is, whose daily menus belong to it.
  public let cafeteriaID: String?
  /// Which marker gives way when two don't fit: the lower number stays.
  public let priority: Int
  public let keywords: [String]
  /// Ratings from one star to five, as of when the places were listed; nil when the list came without them.
  public let ratingDistribution: [Int]?
  public let summary: String?
  public let openingHours: OpeningHours?
  public let hoursNote: String?
  public let phoneNumber: String?
  public let website: URL?
  public let floor: String?

  public init(
    id: String,
    code: String? = nil,
    name: String,
    nameKo: String,
    customSubtitle: String? = nil,
    customSubtitleKo: String? = nil,
    category: CampusPlaceCategory,
    latitude: Double,
    longitude: Double,
    buildingID: String? = nil,
    buildingCode: String? = nil,
    cafeteriaID: String? = nil,
    priority: Int = 0,
    keywords: [String] = [],
    ratingDistribution: [Int]? = nil,
    summary: String? = nil,
    openingHours: OpeningHours? = nil,
    hoursNote: String? = nil,
    phoneNumber: String? = nil,
    website: URL? = nil,
    floor: String? = nil
  ) {
    self.id = id
    self.code = code
    self.name = name
    self.nameKo = nameKo
    self.customSubtitle = customSubtitle
    self.customSubtitleKo = customSubtitleKo
    self.category = category
    self.latitude = latitude
    self.longitude = longitude
    // The mock places are named by their codes.
    self.buildingID = buildingID ?? buildingCode
    self.buildingCode = buildingCode
    self.cafeteriaID = cafeteriaID
    self.priority = priority
    self.keywords = keywords
    self.ratingDistribution = ratingDistribution
    self.summary = summary
    self.openingHours = openingHours
    self.hoursNote = hoursNote
    self.phoneNumber = phoneNumber
    self.website = website
    self.floor = floor
  }
}

public enum CampusPlaceCategory: String, CaseIterable, Hashable, Sendable {
  case building
  case academicBuilding
  case parking
  case cafe
  case cafeteria
  case restaurant
  case dormitory
  case library
  case sportsField
  case clinic
  case pharmacy
  case olevStop
  case store
  case gate
  case theater
  case postOffice
  case printShop
  case smokingArea
  case other
}
