//
//  CampusBuildingMap.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain
import Factory

/// Where a building is on campus, in the user's map style. The map holds still, so that a screen it
/// is part of scrolls over it.
public struct CampusBuildingMap: View {
  private let building: CampusPlace

  @State private var tiles: CampusMapTiles?
  @State private var hasFailed = false
  @State private var camera: CampusMapCamera
  @AppStorage(CampusMapStyle.storageKey) private var style: CampusMapStyle = .standard
  @AppStorage(CampusMapAppearance.storageKey) private var appearance: CampusMapAppearance = .standard
  @Environment(\.colorScheme) private var colorScheme
  @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  public init(building: CampusPlace) {
    self.building = building
    self._camera = State(initialValue: .surroundings(of: building))
  }

  public var body: some View {
    ZStack {
      Rectangle()
        .fill(.fill.tertiary)
      if let tiles {
        CampusMapLibreView(
          tiles: tiles,
          style: style,
          isDark: (appearance.colorScheme(in: style) ?? colorScheme) == .dark,
          camera: camera,
          // The marker stands on its spot, so the spot goes a little below the middle.
          insets: UIEdgeInsets(top: 32, left: 0, bottom: 0, right: 0),
          places: [building],
          selectedPlaceID: building.id,
          showsAllPlaces: true,
          currentLocation: nil,
          route: [],
          directions: [],
          buses: { _ in [] },
          isInteractive: false,
          onSelect: { _ in }
        )
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(Text("Map of \(building.displayNameWithCode)", bundle: .module))
        .overlay(alignment: .bottomLeading) {
          CampusMapCredits(style: style)
            .padding(8)
        }
      } else if hasFailed {
        Label(String(localized: "Map Unavailable", bundle: .module), systemImage: "map")
          .font(.callout)
          .foregroundStyle(.secondary)
      } else {
        ProgressView()
      }
    }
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
}
