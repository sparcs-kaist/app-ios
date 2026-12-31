//
//  CampusMapViewModelProtocol+Helpers.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation
import CoreLocation
import BuddyDomain

/// How many people rated a place, and the percentage who liked it.
struct PlaceApproval: Equatable {
  let count: Int
  let percent: Int
}

/// Read-only lookups every map variant shares, built on the protocol so preview doubles get them too.
extension CampusMapViewModelProtocol {
  var currentLocation: CLLocation {
    CLLocation(latitude: currentLatitude, longitude: currentLongitude)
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

  func distance(to place: CampusPlace) -> CLLocationDistance {
    currentLocation.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
  }

  /// Places in the given categories, nearest first.
  func nearby(_ categories: Set<CampusPlaceCategory>? = nil, limit: Int = 10) -> [CampusPlace] {
    places
      .filter { categories?.contains($0.category) ?? true }
      .sorted { distance(to: $0) < distance(to: $1) }
      .prefix(limit)
      .map { $0 }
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
  /// The best matches come first, and the nearest of those equally good.
  func search(_ query: String) -> [CampusPlace] {
    let query = query.trimmingCharacters(in: .whitespaces)
    guard !query.isEmpty else { return [] }
    return places
      .compactMap { place in place.match(for: query).map { (place: place, match: $0, distance: distance(to: place)) } }
      .sorted { ($0.match, $0.distance) < ($1.match, $1.distance) }
      .map(\.place)
  }

  /// Whether a place is open. A cafeteria goes by the meals it serves today, other places by
  /// their weekly hours; nil when neither is known.
  func openingStatus(of place: CampusPlace, at date: Date) -> OpeningStatus? {
    cafeteriaMenu(for: place)?.status(at: date) ?? place.openingHours?.status(at: date)
  }

  // TODO: Mock numbers. Work these out from real ratings once the backend has a ratings API.
  /// Made up from the place's ID, so a place keeps the same numbers between launches.
  func approval(of place: CampusPlace) -> PlaceApproval {
    let seed = place.id.utf8.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1) }
    return PlaceApproval(count: 5 + Int(seed % 240), percent: 62 + Int(seed / 240 % 37))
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
    let origin = place.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) } ?? currentLocation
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
    return (titleMatches + keywordMatches).min()
  }
}
