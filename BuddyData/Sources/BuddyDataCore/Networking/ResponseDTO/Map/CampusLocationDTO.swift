//
//  CampusLocationDTO.swift
//  BuddyDataCore
//
//  Created by 하정우 on 11/29/26.
//

import Foundation
import BuddyDomain

/// `LocationSummaryResponse` from `GET /v1/locations`.
struct CampusLocationSummaryDTO: Decodable {
  let id: String
  let buildingID: String?
  let code: String?
  let nameEn: String?
  let nameKo: String?
  let type: String?
  let category: String?
  /// Only in the detail response for now; read here too so the list can be searched by keyword
  /// as soon as the backend sends it.
  let keywords: String?
  let latitude: Double?
  let longitude: Double?
  let priority: Int
  let isVisible: Bool
  let timeInfo: CampusLocationTimeInfoDTO?

  enum CodingKeys: String, CodingKey {
    case id
    case buildingID = "building_id"
    case code
    case nameEn = "name_en"
    case nameKo = "name_ko"
    case type
    case category
    case keywords
    case latitude
    case longitude
    case priority
    case isVisible = "is_visible"
    case timeInfo = "time_info"
  }
}

/// `LocationDetailResponse` from `GET /v1/locations/{id}`.
struct CampusLocationDetailDTO: Decodable {
  let id: String
  let keywords: String?
  let notes: CampusLocationNotesDTO?
  let timeInfo: CampusLocationTimeInfoDTO?

  enum CodingKeys: String, CodingKey {
    case id
    case keywords
    case notes
    case timeInfo = "time_info"
  }
}

/// `LocationTimeInfo`: one opening and closing time, the same every day.
struct CampusLocationTimeInfoDTO: Decodable {
  let opensAt: String?
  let closesAt: String?

  enum CodingKeys: String, CodingKey {
    case opensAt = "opens_at"
    case closesAt = "closes_at"
  }
}

/// `Location.notes` is free-form JSON; these are the keys the map knows how to show. Anything else,
/// or a value of an unexpected type, is ignored rather than failing the whole response.
struct CampusLocationNotesDTO: Decodable {
  let summary: String?
  let phoneNumber: String?
  let floor: String?
  let hoursNote: String?

  enum CodingKeys: String, CodingKey {
    case summary
    case phoneNumber = "phone_number"
    case floor
    case hoursNote = "hours_note"
  }

  init(from decoder: Decoder) throws {
    let container = try? decoder.container(keyedBy: CodingKeys.self)
    summary = try? container?.decodeIfPresent(String.self, forKey: .summary)
    phoneNumber = try? container?.decodeIfPresent(String.self, forKey: .phoneNumber)
    floor = try? container?.decodeIfPresent(String.self, forKey: .floor)
    hoursNote = try? container?.decodeIfPresent(String.self, forKey: .hoursNote)
  }
}

// MARK: - Mapping

extension CampusLocationSummaryDTO {
  /// - Parameter codesByID: Campus map codes of every location in the list, keyed by `id`, to name
  ///   the building a facility sits in.
  /// - Returns: `nil` for a location the map cannot place: hidden, or without coordinates.
  func toModel(codesByID: [String: String]) -> CampusPlace? {
    guard isVisible, let latitude, let longitude else { return nil }
    let code = mapCode
    let name = nameEn ?? nameKo ?? code ?? ""
    return CampusPlace(
      id: code ?? id,
      locationID: id,
      code: code,
      name: name,
      nameKo: nameKo ?? name,
      category: placeCategory,
      latitude: latitude,
      longitude: longitude,
      buildingCode: buildingID.flatMap { codesByID[$0] },
      keywords: CampusLocationDetailDTO.keywordList(keywords),
      openingHours: timeInfo?.toModel(),
      priority: priority
    )
  }

  var placeCategory: CampusPlaceCategory {
    CampusLocationCategoryMapper.category(type: type, category: category, nameEn: nameEn, nameKo: nameKo)
  }

  /// The code a place is known by on the map, after `displayCode`. Facilities have none.
  var mapCode: String? {
    CampusLocationCategoryMapper.displayCode(code, category: placeCategory)
  }
}

extension CampusLocationSummaryDTO {
  /// Places from a `GET /v1/locations` body, with each facility tied to its building's code.
  static func places(from data: Data) throws -> [CampusPlace] {
    let locations = try JSONDecoder().decode([CampusLocationSummaryDTO].self, from: data)
    let codesByID = Dictionary(
      locations.compactMap { location in location.mapCode.map { (location.id, $0) } },
      uniquingKeysWith: { first, _ in first }
    )
    return locations.compactMap { $0.toModel(codesByID: codesByID) }
  }
}

extension CampusLocationDetailDTO {
  /// Adds the details to a place from the list, keeping what the list already said about it.
  func merged(into place: CampusPlace) -> CampusPlace {
    CampusPlace(
      id: place.id,
      locationID: place.locationID,
      code: place.code,
      name: place.name,
      nameKo: place.nameKo,
      category: place.category,
      latitude: place.latitude,
      longitude: place.longitude,
      buildingCode: place.buildingCode,
      keywords: Self.keywordList(keywords).isEmpty ? place.keywords : Self.keywordList(keywords),
      summary: notes?.summary ?? place.summary,
      openingHours: timeInfo?.toModel() ?? place.openingHours,
      hoursNote: notes?.hoursNote ?? place.hoursNote,
      phoneNumber: notes?.phoneNumber ?? place.phoneNumber,
      floor: notes?.floor ?? place.floor,
      priority: place.priority
    )
  }

  /// `keywords` is a comma-separated string, e.g. `"OLEV, 올레브, 셔틀"`.
  static func keywordList(_ keywords: String?) -> [String] {
    (keywords ?? "")
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
  }
}

extension CampusLocationTimeInfoDTO {
  func toModel() -> OpeningHours? {
    guard let opens = opensAt.flatMap(Self.minutes), let closes = closesAt.flatMap(Self.minutes) else {
      return nil
    }
    if opens == closes { return .everyDay(.allDay) }
    // `00:00` as a closing time is midnight at the end of the day.
    let closesSameDay = closes == 0 ? 1440 : closes
    if closesSameDay > opens {
      return .everyDay(.init(opens: opens, closes: closesSameDay))
    }
    // Open past midnight: until `closes` in the small hours, and again from `opens` that evening.
    return .everyDay(.init(opens: 0, closes: closes), .init(opens: opens, closes: 1440))
  }

  /// Minutes since midnight for `HH:mm` or `HH:mm:ss`.
  static func minutes(_ time: String) -> Int? {
    let parts = time.split(separator: ":").prefix(2).compactMap { Int($0) }
    guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
    return parts[0] * 60 + parts[1]
  }
}

/// The backend sorts places into fewer categories than the map draws, so a few are told apart by name.
enum CampusLocationCategoryMapper {
  static func category(type: String?, category: String?, nameEn: String?, nameKo: String?) -> CampusPlaceCategory {
    switch category {
    case "GATE": return .gate
    case "BUILDING": return .building
    case "CAFETERIA": return .cafeteria
    case "ACADEMIC_BUILDING": return .academicBuilding
    case "DORMITORY": return .dormitory
    case "PARKING_LOT": return .parking
    case "SPORTS": return .sportsField
    case "HALL": return .theater
    case "CAFE": return .cafe
    case "RESTAURANT": return .restaurant
    case "STORE": return .store
    case "PRINT_SHOP": return .printShop
    case "LIBRARY": return .library
    case "OLEV": return .olevStop
    default:
      let name = [nameEn, nameKo].compactMap { $0 }.joined(separator: " ").lowercased()
      if name.contains("post") || name.contains("우체국") || name.contains("우편") { return .postOffice }
      if name.contains("clinic") || name.contains("hospital") || name.contains("클리닉") || name.contains("병원") {
        return .hospital
      }
      return type == "SERVICE" ? .store : .building
    }
  }

  /// OLEV stops are `O1`… in the backend but `OV1`… on KAIST's signs and in the OLEV timetable.
  static func displayCode(_ code: String?, category: CampusPlaceCategory) -> String? {
    guard let code, category == .olevStop, code.hasPrefix("O"), !code.hasPrefix("OV"),
          Int(code.dropFirst()) != nil else { return code }
    return "OV" + code.dropFirst()
  }
}
