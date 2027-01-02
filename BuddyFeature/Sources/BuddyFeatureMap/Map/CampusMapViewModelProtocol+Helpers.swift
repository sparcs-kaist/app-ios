//
//  CampusMapViewModelProtocol+Helpers.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation
import CoreLocation
import BuddyDomain

/// Read-only lookups every map variant shares, built on the protocol so preview doubles get them too.
extension CampusMapViewModelProtocol {
  /// Where the user is on the map, or nil while that isn't known or is beyond the map's edge.
  var currentLocation: CLLocation? {
    guard case .found(let point) = userLocation, let bounds = tiles?.bounds,
          (bounds.south...bounds.north).contains(point.latitude), (bounds.west...bounds.east).contains(point.longitude) else { return nil }
    return CLLocation(latitude: point.latitude, longitude: point.longitude)
  }

  /// The square of some 50 m the user is in: a way found from elsewhere in it is still good.
  var currentArea: [Int]? {
    currentLocation.map { [Int($0.coordinate.latitude * 2000), Int($0.coordinate.longitude * 1600)] }
  }

  /// Where nearby places are looked for: around the user, or else the middle of campus.
  private var vantagePoint: CLLocation {
    currentLocation ?? CLLocation(latitude: CampusMapCamera.mainCampus.latitude, longitude: CampusMapCamera.mainCampus.longitude)
  }

  var pinnedPlaces: [CampusPlace] {
    pinnedPlaceIDs.compactMap { id in places.first { $0.id == id } }
  }

  func isPinned(_ place: CampusPlace) -> Bool {
    pinnedPlaceIDs.contains(place.id)
  }

  func place(id: String) -> CampusPlace? {
    places.first { $0.id == id }
  }

  /// Nil when the user isn't on the map.
  func distance(to place: CampusPlace) -> CLLocationDistance? {
    currentLocation?.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
  }

  /// Places in the given categories, nearest first.
  func nearby(_ categories: Set<CampusPlaceCategory>? = nil, limit: Int = 10) -> [CampusPlace] {
    let origin = vantagePoint
    let places = self.places.filter { categories?.contains($0.category) ?? true }
    let distances = places.map { origin.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) }
    // By index: the screen asks for these at every update, and whole places are slow to shuffle.
    return places.indices.sorted { distances[$0] < distances[$1] }.prefix(limit).map { places[$0] }
  }

  /// The lectures held in each building, by its ID, in the timetable's order.
  func lecturesByBuilding(in timetable: Timetable?) -> [String: [Lecture]] {
    var lectures: [String: [Lecture]] = [:]
    for lecture in timetable?.lectures ?? [] {
      // Most meet twice a week in the same room.
      for id in Set(lecture.classes.compactMap { $0.building(in: places)?.id }) {
        lectures[id, default: []].append(lecture)
      }
    }
    return lectures
  }

  /// Matches names in either language, codes and keywords, so "카마", "N11" and "Kaimaru" all work.
  /// A Korean word matches at every step of typing it.
  /// The best matches come first, and the nearest of those equally good.
  func search(_ query: String) -> [CampusPlace] {
    let query = query.trimmingCharacters(in: .whitespaces)
    guard !query.isEmpty else { return [] }
    let origin = vantagePoint
    return places
      .compactMap { place in
        place.match(for: query).map { match in
          (place, match, distance: origin.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude)))
        }
      }
      .sorted { ($0.1, $0.distance) < ($1.1, $1.distance) }
      .map(\.0)
  }

  /// Whether a place is open. A cafeteria goes by the meals it serves today, other places by
  /// their weekly hours; nil when neither is known.
  func openingStatus(of place: CampusPlace, at date: Date) -> OpeningStatus? {
    cafeteriaMenu(for: place)?.status(at: date) ?? place.openingHours?.status(at: date)
  }

  /// The code of the building a place is, or is in.
  func buildingCode(of place: CampusPlace) -> String? {
    place.code ?? place.buildingCode ?? building(of: place)?.code
  }

  /// The building a facility sits in.
  func building(of place: CampusPlace) -> CampusPlace? {
    place.buildingID.flatMap(self.place)
  }

  /// Facilities inside a building, such as the restaurants in N11.
  func facilities(in place: CampusPlace) -> [CampusPlace] {
    places.filter { $0.buildingID == place.id }
  }

  /// The OLEV stop nearest to `place`, or to the user when `place` is nil.
  func nearestOLEVStop(to place: CampusPlace? = nil) -> CampusPlace? {
    let origin = place.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) } ?? vantagePoint
    return places
      .filter { $0.category == .olevStop }
      .min {
        origin.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))
          < origin.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
      }
  }

  /// The shuttle's road from stop `index` to the next, or a straight line where the timetable has none.
  func olevRoad(from index: Int) -> [CLLocationCoordinate2D] {
    let stops = olevTimetable.stops
    let path = stops[index].path.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    if path.count > 1 { return path }

    return [stops[index], stops[(index + 1) % stops.count]].compactMap { place(id: $0.placeID)?.coordinate }
  }

  var olevStops: [CampusPlace] {
    olevTimetable.stops.compactMap { place(id: $0.placeID) }
  }
}

/// How well a place answers a search, the best first.
private enum SearchMatch: Int, Comparable {
  /// All of its code or name: "N1" for N1.
  case whole
  /// The start, up to the end of a word: "E6" for E6-1. Or all of a keyword: "스컴" for the Sports Complex.
  case leadingWords
  /// The start: "N1" for N10.
  case prefix
  /// Somewhere inside, or part of a keyword.
  case partial
  /// Only once its last Korean syllable is finished: "도서고" for 도서관.
  case beingTyped

  static func < (lhs: Self, rhs: Self) -> Bool {
    lhs.rawValue < rhs.rawValue
  }
}

private extension CampusPlace {
  func match(for query: String) -> SearchMatch? {
    let titles = [code, name, nameKo, displayNameWithCode].compactMap { $0 }
    let options: String.CompareOptions = [.anchored, .caseInsensitive, .diacriticInsensitive, .widthInsensitive]
    let titleMatches = titles.compactMap { title -> SearchMatch? in
      guard let start = title.range(of: query, options: options, locale: .current) else {
        return title.localizedStandardContains(query) ? .partial : nil
      }
      guard start.upperBound < title.endIndex else { return .whole }
      let next = title[start.upperBound]
      return next.isLetter || next.isNumber ? .prefix : .leadingWords
    }
    let keywordMatches = keywords.compactMap { keyword -> SearchMatch? in
      if keyword.range(of: query, options: options, locale: .current)?.upperBound == keyword.endIndex { return .leadingWords }
      return keyword.localizedStandardContains(query) ? .partial : nil
    }
    if let match = (titleMatches + keywordMatches).min() { return match }
    return (titles + keywords).contains { $0.containsHangul(beingTyped: query) } ? .beingTyped : nil
  }
}
