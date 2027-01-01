//
//  CampusDirections.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import CoreLocation
import Foundation
import BuddyDomain

enum CampusTravelMode: CaseIterable, Hashable {
  case walk
  case olev

  var title: String {
    switch self {
    case .walk: String(localized: "Walk", bundle: .module)
    case .olev: String(localized: "OLEV", bundle: .module)
    }
  }
}

/// What directions are asked for: where from, where to and how.
struct CampusDirections: Hashable {
  enum Stop: Hashable {
    case currentLocation
    /// By ID, as a place's details can arrive meanwhile.
    case place(String)

    var placeID: String? {
      if case .place(let id) = self { id } else { nil }
    }
  }

  enum End: Identifiable {
    case start
    case destination

    var id: Self { self }
  }

  var start: Stop = .currentLocation
  var destination: Stop
  var mode: CampusTravelMode = .walk
  /// Counts the times the user asked again after a failure.
  var attempt = 0

  /// The place whose marker stands out: where the user is going, or leaving when that is a place
  /// and the destination isn't.
  var highlightedPlaceID: String? {
    destination.placeID ?? start.placeID
  }

  mutating func swapEnds() {
    swap(&start, &destination)
  }

  /// Choosing the other end's stop swaps the two, as nobody needs directions to where they are.
  mutating func set(_ stop: Stop, as end: End) {
    switch end {
    case .start where stop == destination, .destination where stop == start: swapEnds()
    case .start: start = stop
    case .destination: destination = stop
    }
  }
}

/// A way found.
enum CampusItinerary: Equatable {
  case walk(CampusRoute)
  case olev(OLEVTrip)
}

/// How the search for a way is going.
enum CampusItineraryState: Equatable {
  case finding
  case found(CampusItinerary)
  /// One end is the user's location, which isn't known.
  case noLocation
  /// The two aren't connected, or no bus today is of any use.
  case notFound
  case failed

  var itinerary: CampusItinerary? {
    if case .found(let itinerary) = self { itinerary } else { nil }
  }
}

/// A stretch of a way, as the map draws it.
struct CampusDirectionsLine: Equatable {
  enum Kind: String {
    case walk
    /// Between a building and the nearest path.
    case approach
    case ride
  }

  let kind: Kind
  let points: [CampusRoute.Point]
}

extension CampusRoute.Point {
  init(_ coordinate: CLLocationCoordinate2D) {
    self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
  }

  var coordinate: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }
}

extension CampusRoute {
  var minutes: Int { duration.wholeMinutes }

  var lines: [CampusDirectionsLine] {
    guard let first = path.first, let last = path.last else { return [] }
    return [
      CampusDirectionsLine(kind: .approach, points: [start, first]),
      CampusDirectionsLine(kind: .walk, points: path),
      CampusDirectionsLine(kind: .approach, points: [last, end]),
    ]
  }
}

extension TimeInterval {
  /// At least one.
  var wholeMinutes: Int {
    Swift.max(1, Int((self / 60).rounded()))
  }

  /// "12 min" or "1 hr 12 min".
  var travelTimeText: String {
    Duration.seconds(wholeMinutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
  }
}

extension CampusMapViewModelProtocol {
  /// Nil when the place is no longer on the map, or the user isn't.
  func point(of stop: CampusDirections.Stop) -> CampusRoute.Point? {
    switch stop {
    case .currentLocation: currentLocation.map { CampusRoute.Point($0.coordinate) }
    case .place(let id): place(id: id).map { CampusRoute.Point($0.coordinate) }
    }
  }

  func name(of stop: CampusDirections.Stop) -> String {
    switch stop {
    case .currentLocation: String(localized: "My Location", bundle: .module)
    case .place(let id): place(id: id)?.displayNameWithCode ?? ""
    }
  }

  func lines(of itinerary: CampusItinerary) -> [CampusDirectionsLine] {
    switch itinerary {
    case .walk(let walk):
      return walk.lines
    case .olev(let trip):
      let count = olevTimetable.stops.count
      // A refreshed timetable may have fewer stops than the one the trip was planned with.
      guard max(trip.ride.boardingStop, trip.ride.alightingStop) < count else { return trip.walkToStop.lines + trip.walkFromStop.lines }
      let legs = (trip.ride.alightingStop - trip.ride.boardingStop + count) % count
      let road = (0..<legs).flatMap { olevRoad(from: (trip.ride.boardingStop + $0) % count) }
      return trip.walkToStop.lines + [CampusDirectionsLine(kind: .ride, points: road.map { CampusRoute.Point($0) })] + trip.walkFromStop.lines
    }
  }

  func olevStopName(_ index: Int) -> String {
    guard olevTimetable.stops.indices.contains(index) else { return "" }
    return place(id: olevTimetable.stops[index].placeID)?.displayName ?? ""
  }
}
