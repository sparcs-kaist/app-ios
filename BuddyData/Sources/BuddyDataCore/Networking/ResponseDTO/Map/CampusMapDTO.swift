//
//  CampusMapDTO.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// Names and notes come in both languages; the domain keeps the one the user reads.
private var prefersKorean: Bool {
  Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
}

/// "09:30" as minutes since midnight.
private func minutes(_ time: String) -> Int? {
  let parts = time.split(separator: ":").compactMap { Int($0) }
  guard parts.count >= 2 else { return nil }
  return parts[0] * 60 + parts[1]
}

/// Midnight on campus of "2027-02-06".
private func campusDate(_ date: String) -> Date? {
  let parts = date.split(separator: "-").compactMap { Int($0) }
  guard parts.count == 3 else { return nil }
  return Calendar.kaist.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
}

/// `Calendar` weekdays by the backend's names.
private let weekdays = ["sun": 1, "mon": 2, "tue": 3, "wed": 4, "thu": 5, "fri": 6, "sat": 7]

// MARK: - Release

struct CampusMapManifestDTO: Codable, Sendable {
  struct File: Codable, Sendable {
    let url: URL
    let sha256: String
  }

  static let tiles = "campus.pmtiles"
  static let busRoutes = "bus_routes.geojson"
  static let roads = "routing/graph.json"
  static let landmarks = "landmarks/landmarks.json"
  /// The textures all landmarks share.
  static let materials = "landmarks/finishes/"

  /// West, south, east, north.
  let bounds: [Double]
  let files: [String: File]
}

struct CampusLandmarkDTO: Decodable, Sendable {
  let id: String
  let lat: Double
  let lon: Double
  let bearing: Double
  let scale: Double
  /// The packed model by its name in the release, as with the files below.
  let packed: String?
  let rich: Light?

  struct Light: Decodable, Sendable {
    let bounds: [[Double]]
    let day: String?
    let night: String?
    let windows: String?
    let floors: String?
    let floorSize: Int?
    let floorLevels: [Double]?

    var files: [String] { [day, night, windows, floors].compactMap { $0 } }

    /// Nil where the bounds make no sense: nothing would fall in the right place.
    func toModel(files: [String: URL]) -> CampusLandmark.Light? {
      guard bounds.count == 3, bounds.allSatisfy({ $0.count == 2 && $0[0] < $0[1] }) else { return nil }
      var shadows: CampusLandmark.Floors?
      if let url = floors.flatMap({ files[$0] }), let floorSize, let floorLevels {
        shadows = CampusLandmark.Floors(url: url, size: floorSize, levels: floorLevels)
      }
      return CampusLandmark.Light(
        bounds: bounds.map { $0[0]...$0[1] },
        day: day.flatMap { files[$0] },
        night: night.flatMap { files[$0] },
        windows: windows.flatMap { files[$0] },
        floors: shadows
      )
    }
  }

  /// - Parameter files: where the release's files are on this device, by name.
  func toModel(modelURL: URL, files: [String: URL], materials: [String: URL]) -> CampusLandmark {
    CampusLandmark(
      id: id, latitude: lat, longitude: lon, bearing: bearing, scale: scale,
      modelURL: modelURL, light: rich?.toModel(files: files), materials: materials
    )
  }
}

// MARK: - Places

struct CampusPlacesDTO: Decodable {
  struct Feature: Decodable {
    struct Geometry: Decodable {
      /// Longitude, latitude.
      let coordinates: [Double]
    }

    struct Properties: Decodable {
      let id: String
      let buildingID: String?
      let code: String?
      let nameKo: String?
      let nameEn: String?
      /// Null for most places, and missing from older servers and the lists saved from them.
      let subtitleKo: String?
      let subtitleEn: String?
      let category: String?
      let priority: Int
      let cafeteriaID: String?
      let keywords: String?
      /// Missing from older servers, and from lists saved before it was there.
      let ratingDistribution: [Int]?

      enum CodingKeys: String, CodingKey {
        case id, code, category, priority, keywords
        case buildingID = "building_id"
        case nameKo = "name_ko"
        case nameEn = "name_en"
        case subtitleKo = "subtitle_ko"
        case subtitleEn = "subtitle_en"
        case cafeteriaID = "cafeteria_id"
        case ratingDistribution = "rating_distribution"
      }
    }

    let geometry: Geometry
    let properties: Properties
  }

  /// A feature, or nil where it can't be read: one bad entry is no reason to lose the other places.
  private struct ReadableFeature: Decodable {
    let feature: Feature?

    init(from decoder: any Decoder) {
      do {
        feature = try Feature(from: decoder)
      } catch {
        logger.error("Skipped a place: \(String(describing: error), privacy: .public)")
        feature = nil
      }
    }
  }

  private enum CodingKeys: String, CodingKey {
    case features
  }

  let features: [Feature]

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let entries = try container.decode([ReadableFeature].self, forKey: .features)
    features = entries.compactMap(\.feature)
    // Not a bad entry, but another format: better the places seen last than none at all.
    guard entries.isEmpty || !features.isEmpty else {
      throw DecodingError.dataCorruptedError(forKey: .features, in: container, debugDescription: "No readable place")
    }
  }

  func toModel() -> [CampusPlace] {
    let codes = features.reduce(into: [String: String]()) { $0[$1.properties.id] = $1.properties.code }
    return features.compactMap { feature in
      let place = feature.properties
      guard feature.geometry.coordinates.count >= 2, let name = place.nameEn ?? place.nameKo else { return nil }
      return CampusPlace(
        id: place.id,
        code: place.code,
        name: name,
        nameKo: place.nameKo ?? name,
        customSubtitle: place.subtitleEn,
        customSubtitleKo: place.subtitleKo,
        category: CampusPlaceCategory(backendName: place.category),
        latitude: feature.geometry.coordinates[1],
        longitude: feature.geometry.coordinates[0],
        buildingID: place.buildingID,
        buildingCode: place.buildingID.flatMap { codes[$0] },
        cafeteriaID: place.cafeteriaID,
        priority: place.priority,
        keywords: splitKeywords(place.keywords),
        ratingDistribution: place.ratingDistribution
      )
    }
  }
}

/// The backend keeps a place's keywords as one line, with commas between them.
private func splitKeywords(_ keywords: String?) -> [String] {
  (keywords ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

private extension CampusPlaceCategory {
  init(backendName: String?) {
    self = switch backendName {
    case "GATE": .gate
    case "BUILDING": .building
    case "CAFETERIA": .cafeteria
    case "ACADEMIC_BUILDING": .academicBuilding
    case "DORMITORY": .dormitory
    case "PARKING_LOT": .parking
    case "SPORTS": .sportsField
    case "HALL": .theater
    case "CAFE": .cafe
    case "RESTAURANT": .restaurant
    case "STORE": .store
    case "PRINT_SHOP": .printShop
    case "LIBRARY": .library
    case "OLEV": .olevStop
    case "POST_OFFICE": .postOffice
    case "CLINIC": .clinic
    case "PHARMACY": .pharmacy
    case "SMOKING_AREA": .smokingArea
    default: .other
    }
  }
}

struct CampusPlaceDetailsDTO: Decodable {
  struct Hours: Decodable {
    /// A day of the coming month whose hours differ from its weekday's.
    struct SpecialDay: Decodable {
      let date: String
      let ranges: [[String]]
      let isHoliday: Bool
      let name: [String: String]?

      enum CodingKeys: String, CodingKey {
        case date, ranges, name
        case isHoliday = "is_holiday"
      }
    }

    let weekly: [String: [[String]]]
    let note: [String: String]?
    /// Missing from a server that does not know of them yet.
    let specialDays: [SpecialDay]?

    enum CodingKeys: String, CodingKey {
      case weekly, note
      case specialDays = "special_days"
    }
  }

  struct MenuItem: Decodable {
    let nameKo: String
    let nameEn: String?
    let price: Int

    enum CodingKeys: String, CodingKey {
      case price
      case nameKo = "name_ko"
      case nameEn = "name_en"
    }
  }

  struct Notes: Decodable {
    let phone: String?
    let website: String?
    /// Its page in English, if it has one of its own.
    let websiteEn: String?
    /// By language.
    let description: [String: String]?

    enum CodingKeys: String, CodingKey {
      case phone, website, description
      case websiteEn = "website_en"
    }

    init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      phone = try container.decodeIfPresent(String.self, forKey: .phone)
      website = try container.decodeIfPresent(String.self, forKey: .website)
      websiteEn = try container.decodeIfPresent(String.self, forKey: .websiteEn)
      // One language may be null. Whatever it is, it shouldn't cost the place its phone number.
      description = (try? container.decodeIfPresent([String: String?].self, forKey: .description))?.compactMapValues { $0 }
    }
  }

  let id: String
  let keywords: String?
  let hours: Hours?
  let notes: Notes?
  let menu: [MenuItem]?

  func toModel() -> CampusPlaceDetails {
    CampusPlaceDetails(
      keywords: splitKeywords(keywords),
      summary: summary,
      openingHours: hours.flatMap(openingHours),
      hoursNote: hours?.note.flatMap(localized),
      phoneNumber: notes?.phone,
      website: website,
      menu: restaurantMenu
    )
  }

  private var summary: String? {
    let text = notes?.description.flatMap(localized)?.trimmingCharacters(in: .whitespacesAndNewlines)
    return text?.isEmpty == false ? text : nil
  }

  private var website: URL? {
    let korean = webPage(notes?.website), english = webPage(notes?.websiteEn)
    return prefersKorean ? korean ?? english : english ?? korean
  }

  /// Only a web page: a tap on it opens whatever the address says.
  private func webPage(_ address: String?) -> URL? {
    guard let url = address.flatMap({ URL(string: $0) }),
      ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil else { return nil }
    return url
  }

  /// Nil when only a note is known, which must not read as closed all week. The server sends every
  /// day empty then.
  private func openingHours(_ hours: Hours) -> OpeningHours? {
    var weekly: [Int: [OpeningHours.Interval]] = [:]
    for (day, ranges) in hours.weekly {
      guard let weekday = weekdays[day] else { continue }
      weekly[weekday] = intervals(ranges)
    }
    var special: [Date: OpeningHours.SpecialDay] = [:]
    for day in hours.specialDays ?? [] {
      guard let date = campusDate(day.date) else { continue }
      special[date] = OpeningHours.SpecialDay(
        intervals: intervals(day.ranges),
        isHoliday: day.isHoliday,
        name: day.name.flatMap(localized)
      )
    }
    guard !special.isEmpty || weekly.values.contains(where: { !$0.isEmpty }) else { return nil }
    return OpeningHours(weekly: weekly, special: special)
  }

  private func intervals(_ ranges: [[String]]) -> [OpeningHours.Interval] {
    ranges
      .compactMap { range in
        guard range.count == 2, let opens = minutes(range[0]), let closes = minutes(range[1]) else { return nil }
        return OpeningHours.Interval(opens: opens, closes: closes)
      }
      .sorted { $0.opens < $1.opens }
  }

  private func localized(_ text: [String: String]) -> String? {
    prefersKorean ? text["ko"] ?? text["en"] : text["en"] ?? text["ko"]
  }

  private var restaurantMenu: RestaurantMenu? {
    guard let menu, !menu.isEmpty else { return nil }
    let items = menu.enumerated().map { index, item in
      RestaurantMenuItem(
        id: "\(id)-\(index)",
        name: prefersKorean ? item.nameKo : item.nameEn ?? item.nameKo,
        price: item.price
      )
    }
    return RestaurantMenu(placeID: id, sections: [RestaurantMenuSection(id: id, title: "", items: items)])
  }
}

// MARK: - Shuttle

struct BusRouteDTO: Decodable {
  struct Stop: Decodable {
    let locationID: String
    let minutes: Int

    enum CodingKeys: String, CodingKey {
      case minutes
      case locationID = "location_id"
    }
  }

  struct Timetable: Decodable {
    let days: [String]
    let departures: [String]
  }

  let id: String
  let kind: String
  let stops: [Stop]
  let timetables: [Timetable]
  /// Whether the last stop is the first one again.
  let loop: Bool

  /// `line` is the road the bus takes, start to end; empty when unknown.
  func toModel(line: [OLEVTimetable.PathPoint], places: [String: CampusPlace]) -> OLEVTimetable {
    let isLoop = loop && stops.count > 2
    let legs = Self.legs(of: line, at: stops.map { places[$0.locationID] })
    let riding = isLoop ? Array(stops.dropLast()) : stops
    return OLEVTimetable(
      services: timetables.map { table in
        OLEVTimetable.Service(
          days: Set(table.days.compactMap { weekdays[$0] }),
          departures: table.departures.compactMap(minutes)
        )
      },
      stops: riding.enumerated().map { index, stop in
        OLEVTimetable.Stop(
          placeID: stop.locationID,
          offset: stop.minutes,
          path: legs.indices.contains(index) ? legs[index] : []
        )
      },
      loopDuration: isLoop ? stops.last?.minutes : nil
    )
  }

  /// The road from each stop to the next, empty on either side of one that isn't among the places: where
  /// the line passes that one is unknown.
  private static func legs(of line: [OLEVTimetable.PathPoint], at stops: [CampusPlace?]) -> [[OLEVTimetable.PathPoint]] {
    let known = stops.indices.filter { stops[$0] != nil }
    var legs = [[OLEVTimetable.PathPoint]](repeating: [], count: max(stops.count - 1, 0))
    let cuts = cut(
      line, at: stops.compactMap { $0 }, startsAtFirst: known.first == stops.startIndex, endsAtLast: known.last == stops.indices.last
    )
    for (leg, ends) in zip(cuts, zip(known, known.dropFirst())) where ends.1 == ends.0 + 1 {
      legs[ends.0] = leg
    }
    return legs
  }

  /// Cuts the line where it passes each stop. A road can be driven twice, so each stop is looked for
  /// past the one before it, and only as far as leaves the later stops somewhere to be: all cuts
  /// are chosen together, for the least total distance between stops and line.
  private static func cut(
    _ line: [OLEVTimetable.PathPoint], at stops: [CampusPlace], startsAtFirst: Bool, endsAtLast: Bool
  ) -> [[OLEVTimetable.PathPoint]] {
    guard line.count >= stops.count, stops.count > 1 else { return [] }

    // best[i]: the least total for the stops so far with the last of them at or before point i.
    var best = [Double](repeating: 0, count: line.count)
    var choices: [[Int]] = []
    for (order, stop) in stops.enumerated() {
      let scale = cos(stop.latitude * .pi / 180)
      var next = [Double](repeating: .infinity, count: line.count)
      var choice = [Int](repeating: 0, count: line.count)
      for (index, point) in line.enumerated() {
        let x = (point.longitude - stop.longitude) * scale, y = point.latitude - stop.latitude
        let before = order == 0 ? 0 : index == 0 ? .infinity : best[index - 1]
        let total = before + (x * x + y * y)
        let carried = index == 0 ? .infinity : next[index - 1]
        // The line starts at the route's first stop and ends at its last.
        let isAllowed = (order > 0 || !startsAtFirst || index == 0)
          && (order < stops.count - 1 || !endsAtLast || index == line.count - 1)
        if isAllowed, total <= carried {
          next[index] = total
          choice[index] = index
        } else {
          next[index] = carried
          choice[index] = index == 0 ? 0 : choice[index - 1]
        }
      }
      best = next
      choices.append(choice)
    }
    guard best.last?.isFinite == true else { return [] }

    var cuts: [Int] = []
    var limit = line.count - 1
    for choice in choices.reversed() {
      let cut = choice[limit]
      cuts.insert(cut, at: 0)
      limit = max(cut - 1, 0)
    }
    return zip(cuts, cuts.dropFirst()).map { $0 < $1 ? Array(line[$0...$1]) : [] }
  }
}

/// The lines to draw, one per route.
struct BusRouteLinesDTO: Decodable {
  struct Feature: Decodable {
    struct Geometry: Decodable {
      let coordinates: [[Double]]
    }

    struct Properties: Decodable {
      let routeID: String

      enum CodingKeys: String, CodingKey {
        case routeID = "route_id"
      }
    }

    let geometry: Geometry
    let properties: Properties
  }

  let features: [Feature]

  func line(of routeID: String) -> [OLEVTimetable.PathPoint] {
    let coordinates = features.first { $0.properties.routeID == routeID }?.geometry.coordinates ?? []
    return coordinates.compactMap { point in
      point.count >= 2 ? OLEVTimetable.PathPoint(latitude: point[1], longitude: point[0]) : nil
    }
  }
}

// MARK: - Menus

struct CampusCafeteriaMenuDTO: Decodable {
  struct Cafeteria: Decodable {
    let id: String
  }

  struct Meal: Decodable {
    let type: String
    let startsAt: String?
    let endsAt: String?
    let menus: [Menu]
    let notes: [String]

    enum CodingKeys: String, CodingKey {
      case type, menus, notes
      case startsAt = "starts_at"
      case endsAt = "ends_at"
    }
  }

  struct Menu: Decodable {
    let name: String?
    let price: Int?
    let kcal: Int?
    let isSoldOut: Bool
    let items: [String]

    enum CodingKeys: String, CodingKey {
      case name, price, kcal, items
      case isSoldOut = "sold_out"
    }
  }

  let cafeteria: Cafeteria
  let meals: [Meal]

  func toModel(placeID: String, date: Date) -> CafeteriaMenu {
    CafeteriaMenu(
      placeID: placeID,
      date: date,
      meals: meals.compactMap { meal in
        guard let kind = MealKind(rawValue: meal.type), !meal.menus.isEmpty || !meal.notes.isEmpty else { return nil }
        return CafeteriaMeal(
          kind: kind,
          serving: serving(meal),
          courses: meal.menus.enumerated().map { index, menu in
            CafeteriaCourse(
              id: "\(placeID)-\(meal.type)-\(index)",
              name: menu.name,
              dishes: menu.items,
              price: menu.price,
              calories: menu.kcal,
              isSoldOut: menu.isSoldOut
            )
          },
          notes: meal.notes
        )
      }
    )
  }

  /// The times are already campus time ("2026-12-30T11:20:00+09:00"), which is what to show.
  private func serving(_ meal: Meal) -> OpeningHours.Interval? {
    func time(_ date: String?) -> Int? {
      date?.split(separator: "T").last.flatMap { minutes(String($0.prefix(5))) }
    }
    guard let opens = time(meal.startsAt), let closes = time(meal.endsAt) else { return nil }
    return OpeningHours.Interval(opens: opens, closes: closes)
  }
}
