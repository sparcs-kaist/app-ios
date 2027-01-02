//
//  CampusMapCamera.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import CoreLocation
import Foundation
import BuddyDomain

/// Somewhere to move the map to. Each one is a move of its own, so asking for the same place twice
/// goes back there after the map has been dragged away.
struct CampusMapCamera: Equatable {
  enum Target {
    case campus
    /// At least as close as `zoom`.
    case point(CLLocationCoordinate2D, zoom: Double)
    case fitting([CLLocationCoordinate2D], margin: CGFloat = 36)
  }

  let target: Target
  private let id = UUID()

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.id == rhs.id
  }

  /// The whole main campus, Main Gate to the north dorms.
  static var campus: Self { Self(target: .campus) }

  static func focused(on place: CampusPlace) -> Self {
    Self(target: .point(place.coordinate, zoom: placeZoom))
  }

  /// Far enough out for landmarks around the place, such as the pond, to tell where on campus it is.
  static func surroundings(of place: CampusPlace) -> Self {
    Self(target: .point(place.coordinate, zoom: 14.3))
  }

  static func location(_ coordinate: CLLocationCoordinate2D) -> Self {
    Self(target: .point(coordinate, zoom: 16.3))
  }

  /// Frames `places`. Those on the other campuses, kilometres away, count only when there are no
  /// others: they would leave the main campus a speck.
  static func fitting(_ places: [CampusPlace]) -> Self {
    let center = CLLocation(latitude: mainCampus.latitude, longitude: mainCampus.longitude)
    let near = places.filter {
      center.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) < 2000
    }
    let coordinates = (near.isEmpty ? places : near).map(\.coordinate)
    return switch coordinates.count {
    case 0: .campus
    case 1: Self(target: .point(coordinates[0], zoom: placeZoom))
    default: Self(target: .fitting(coordinates))
    }
  }

  /// The whole of a way, wherever it goes.
  static func fitting(_ lines: [CampusDirectionsLine]) -> Self {
    Self(target: .fitting(lines.flatMap(\.points).map(\.coordinate)))
  }

  /// The whole of a ride. At least about a kilometre across, so that ends side by side still show the
  /// streets around them.
  static func ride(along points: [CampusRoute.Point]) -> Self {
    let latitudes = points.map(\.latitude), longitudes = points.map(\.longitude)
    let south = latitudes.min() ?? 0, north = latitudes.max() ?? 0
    let west = longitudes.min() ?? 0, east = longitudes.max() ?? 0
    let latitudeMargin = max(0.009 - (north - south), 0) / 2
    let longitudeMargin = max(0.011 - (east - west), 0) / 2
    return Self(target: .fitting([
      CLLocationCoordinate2D(latitude: south - latitudeMargin, longitude: west - longitudeMargin),
      CLLocationCoordinate2D(latitude: north + latitudeMargin, longitude: east + longitudeMargin)
    ], margin: 16))
  }

  /// Close enough for every place around to show.
  private static let placeZoom = 17.1

  static let mainCampus = CLLocationCoordinate2D(latitude: 36.3701, longitude: 127.3618)
}
