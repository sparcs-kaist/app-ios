//
//  CampusMapContent.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import CoreLocation
import SwiftUI
import UIKit
import BuddyDomain
import TimetableUI

/// The campus map: a marker per place, the OLEV route with its buses when OLEV is in focus, and the
/// user's location.
struct CampusMapContent: View {
  let viewModel: CampusMapViewModelProtocol
  let tiles: CampusMapTiles
  let places: [CampusPlace]
  let camera: CampusMapCamera
  @Binding var selection: String?
  /// Draws the OLEV route and its buses; only while OLEV is in focus, so it doesn't clutter the map.
  var showsOLEVRoute: Bool = false
  /// The way to draw from one place to another.
  var directions: [CampusDirectionsLine] = []
  /// Shows every one of `places`, even where markers overlap.
  var showsAllPlaces: Bool = false
  /// The user's lectures to name under each place, by its ID.
  var lectures: [String: [Lecture]] = [:]

  @AppStorage(CampusMapStyle.storageKey) private var style: CampusMapStyle = .standard
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.timetableTheme) private var timetableTheme

  var body: some View {
    GeometryReader { proxy in
      CampusMapLibreView(
        tiles: tiles,
        style: style,
        isDark: colorScheme == .dark,
        camera: camera,
        insets: UIEdgeInsets(
          top: proxy.safeAreaInsets.top,
          left: proxy.safeAreaInsets.leading,
          bottom: proxy.safeAreaInsets.bottom,
          right: proxy.safeAreaInsets.trailing
        ),
        places: places,
        landmarks: viewModel.landmarks,
        selectedPlaceID: selection,
        showsAllPlaces: showsAllPlaces,
        lectures: lectures.mapValues { lectures in
          lectures.map { CampusMapLecture(name: $0.name, color: UIColor(timetableTheme.color(forCourseID: $0.courseID))) }
        },
        currentLocation: viewModel.currentLocation?.coordinate,
        route: showsOLEVRoute ? routeCoordinates : [],
        directions: directions,
        buses: { date in viewModel.olevTimetable.buses(at: date).map(coordinate) },
        onSelect: { selection = $0 }
      )
      .ignoresSafeArea()
    }
    .overlay(alignment: .bottomLeading) {
      CampusMapCredits(style: style)
        .padding(.leading, 12)
        .padding(.bottom, 4)
    }
  }

  /// The whole loop along the roads, with its corners rounded.
  private var routeCoordinates: [CLLocationCoordinate2D] {
    let points = viewModel.olevTimetable.stops.indices.flatMap(viewModel.olevRoad)
    // Legs meet at each stop, so drop the repeated point where one ends and the next begins.
    let path = points.reduce(into: [CLLocationCoordinate2D]()) { path, point in
      if let last = path.last, last.distance(to: point) < 1 { return }
      path.append(point)
    }
    return path.roundingCorners(radius: 15)
  }

  /// Places a bus the right distance along the road between its two stops.
  private func coordinate(of bus: OLEVBusPosition) -> CLLocationCoordinate2D {
    guard viewModel.olevTimetable.stops.indices.contains(bus.fromStopIndex) else {
      return CampusMapCamera.mainCampus
    }
    let points = viewModel.olevRoad(from: bus.fromStopIndex)
    guard let first = points.first else { return CampusMapCamera.mainCampus }

    let lengths = zip(points, points.dropFirst()).map { $0.distance(to: $1) }
    var remaining = lengths.reduce(0, +) * bus.fraction
    for (index, length) in lengths.enumerated() {
      guard remaining > length, index < lengths.count - 1 else {
        return points[index].moved(toward: points[index + 1], by: length > 0 ? min(remaining / length, 1) : 0)
      }
      remaining -= length
    }
    return first
  }
}

private extension CLLocationCoordinate2D {
  func distance(to other: CLLocationCoordinate2D) -> CLLocationDistance {
    CLLocation(latitude: latitude, longitude: longitude)
      .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
  }

  func moved(toward other: CLLocationCoordinate2D, by fraction: Double) -> CLLocationCoordinate2D {
    CLLocationCoordinate2D(
      latitude: latitude + (other.latitude - latitude) * fraction,
      longitude: longitude + (other.longitude - longitude) * fraction
    )
  }
}

private extension Array where Element == CLLocationCoordinate2D {
  /// Swaps each corner for a short curve so the line turns smoothly instead of kinking at every
  /// junction. `radius` caps how far back from the corner the curve starts, which keeps it on the
  /// road; the path is treated as closed, so the corner where it rejoins its start is rounded too.
  func roundingCorners(radius: CLLocationDistance, steps: Int = 6) -> [CLLocationCoordinate2D] {
    guard count > 2 else { return self }
    var rounded: [CLLocationCoordinate2D] = []

    for index in indices {
      let corner = self[index]
      let previous = self[(index - 1 + count) % count], next = self[(index + 1) % count]
      let inLength = corner.distance(to: previous), outLength = corner.distance(to: next)
      guard inLength > 0, outLength > 0 else { continue }

      // Where the curve leaves the incoming leg and joins the outgoing one.
      let start = corner.moved(toward: previous, by: Swift.min(radius / inLength, 0.5))
      let end = corner.moved(toward: next, by: Swift.min(radius / outLength, 0.5))
      // A quadratic Bézier with the corner as its control point.
      for step in 0...steps {
        let t = Double(step) / Double(steps)
        let a = start.moved(toward: corner, by: t), b = corner.moved(toward: end, by: t)
        rounded.append(a.moved(toward: b, by: t))
      }
    }
    return rounded + rounded.prefix(1)
  }
}
