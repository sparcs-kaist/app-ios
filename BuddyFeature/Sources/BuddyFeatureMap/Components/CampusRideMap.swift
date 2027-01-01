//
//  CampusRideMap.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import SwiftUI
import CoreLocation
import BuddyDomain
import Factory

/// A ride from one place to another, in the user's map style: a marker at each end and, once known,
/// the roads between them. With one end yet to be chosen it shows the other, and with neither, campus. The map holds still and
/// keeps the whole ride clear of `insets`.
public struct CampusRideMap: View {
  public struct Stop: Equatable {
    let name: String
    let point: CampusRoute.Point

    public init(name: String, point: CampusRoute.Point) {
      self.name = name
      self.point = point
    }
  }

  private let source: Stop?
  private let destination: Stop?
  private let route: CampusRoute?
  /// What covers the map, from the edges of the view.
  private let insets: EdgeInsets
  /// Whether there is a button in the top leading corner to keep clear of too.
  private let hasCornerButton: Bool
  /// Where the credits go, from the edges of the view.
  private let creditsInsets: EdgeInsets

  @State private var tiles: CampusMapTiles?
  @State private var hasFailed = false
  @State private var size: CGSize = .zero
  @State private var camera: CampusMapCamera
  @AppStorage(CampusMapStyle.storageKey) private var style: CampusMapStyle = .standard
  @AppStorage(CampusMapAppearance.storageKey) private var appearance: CampusMapAppearance = .standard
  @Environment(\.colorScheme) private var colorScheme
  @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  /// The credits sit just inside `insets`, unless they have some of their own.
  public init(
    source: Stop?,
    destination: Stop?,
    route: CampusRoute?,
    insets: EdgeInsets,
    creditsInsets: EdgeInsets? = nil,
    hasCornerButton: Bool = false
  ) {
    self.source = source
    self.destination = destination
    self.route = route
    self.insets = insets
    self.hasCornerButton = hasCornerButton
    self.creditsInsets = creditsInsets ?? EdgeInsets(
      top: 0,
      leading: max(insets.leading, 12),
      bottom: insets.bottom + 4,
      trailing: max(insets.trailing, 12)
    )
    self._camera = State(initialValue: Self.camera(on: [source, destination].compactMap { $0?.point } + (route?.path ?? [])))
  }

  private var stops: [Stop] { [source, destination].compactMap(\.self) }

  /// Everything to keep in view.
  private var points: [CampusRoute.Point] { stops.map(\.point) + (route?.path ?? []) }

  public var body: some View {
    ZStack {
      if let tiles, stops.allSatisfy({ tiles.bounds.contains($0.point) }) {
        CampusMapLibreView(
          tiles: tiles,
          style: style,
          isDark: (appearance.colorScheme(in: style) ?? colorScheme) == .dark,
          camera: camera,
          insets: rideInsets,
          places: [],
          selectedPlaceID: nil,
          showsAllPlaces: false,
          currentLocation: nil,
          route: [],
          directions: route.map { [CampusDirectionsLine(kind: .ride, points: $0.path)] } ?? [],
          buses: { _ in [] },
          isRide: true,
          rideStart: source,
          rideEnd: destination,
          isInteractive: false,
          onSelect: { _ in }
        )
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(label)
        .accessibilityHidden(stops.isEmpty)
        .overlay(alignment: creditsAlignment) {
          CampusMapCredits(style: style)
            .padding(creditsInsets)
        }
      } else if hasFailed || tiles != nil {
        // No connection, or a ride beyond the map.
        Label(String(localized: "Map Unavailable", bundle: .module), systemImage: "map")
          .font(.callout)
          .foregroundStyle(.secondary)
          .padding(insets)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    // The details can be measured, and the route found, after the map is up.
    .onChange(of: rideInsets) { frameRide() }
    .onChange(of: route) { frameRide() }
    .onChange(of: stops) { frameRide() }
    .task {
      guard tiles == nil else { return }
      do {
        // The saved map is there at once, with or without a connection.
        if let saved = await campusMapRepository?.savedMap() {
          tiles = saved.tiles
        } else {
          tiles = try await campusMapRepository?.fetchTiles()
        }
        hasFailed = tiles == nil
      } catch {
        hasFailed = !Task.isCancelled
      }
    }
  }

  private var label: Text {
    if let source, let destination {
      Text("Map from \(source.name) to \(destination.name)", bundle: .module)
    } else {
      Text("Map of \(stops.first?.name ?? "")", bundle: .module)
    }
  }

  /// Away from the lower marker, whose name the credits would cover.
  private var creditsAlignment: Alignment {
    guard let source, let destination else { return .bottomLeading }
    let (lower, upper) = source.point.latitude < destination.point.latitude ? (source, destination) : (destination, source)
    return lower.point.longitude < upper.point.longitude ? .bottomTrailing : .bottomLeading
  }

  /// `insets`, and more where the upper marker could be under the button: below it or beside it,
  /// whichever leaves the ride larger.
  private var rideInsets: UIEdgeInsets {
    let plain = UIEdgeInsets(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
    let stops = stops.sorted { $0.point.latitude > $1.point.latitude }
    guard hasCornerButton, stops.count == 2, stops[0].point.longitude < stops[1].point.longitude else { return plain }
    var below = plain, beside = plain
    below.top += 62
    beside.left += 60
    return scale(within: below) > scale(within: beside) ? below : beside
  }

  /// How large the ride is drawn with `insets` around it, in points a degree of latitude.
  private func scale(within insets: UIEdgeInsets) -> CGFloat {
    let latitudes = points.map(\.latitude), longitudes = points.map(\.longitude)
    let height = (latitudes.max() ?? 0) - (latitudes.min() ?? 0)
    let width = ((longitudes.max() ?? 0) - (longitudes.min() ?? 0)) * cos((latitudes.min() ?? 0) * .pi / 180)
    return min(
      (size.width - insets.left - insets.right) / max(width, 0.0001),
      (size.height - insets.top - insets.bottom) / max(height, 0.0001)
    )
  }

  /// Whether a ride is further across than it is up and down.
  static func isWide(_ stops: [Stop]) -> Bool {
    let longitudes = stops.map(\.point.longitude), latitudes = stops.map(\.point.latitude)
    guard let west = longitudes.min(), let east = longitudes.max(), let south = latitudes.min(), let north = latitudes.max() else {
      return false
    }
    return (east - west) * cos(south * .pi / 180) > north - south
  }

  private func frameRide() {
    camera = Self.camera(on: points)
  }

  private static func camera(on points: [CampusRoute.Point]) -> CampusMapCamera {
    points.isEmpty ? .campus : .ride(along: points)
  }
}

private extension CampusMapTiles.Bounds {
  func contains(_ point: CampusRoute.Point) -> Bool {
    (south...north).contains(point.latitude) && (west...east).contains(point.longitude)
  }
}
