//
//  CampusMapView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import BuddyDomain

public struct CampusMapView: View {
  @State private var viewModel: CampusMapViewModelProtocol
  /// The ID of a place to open, cleared once it is.
  @Binding private var placeToShow: String?
  @Environment(\.scenePhase) private var scenePhase

  public init(
    _ viewModel: CampusMapViewModelProtocol = CampusMapViewModel(),
    placeToShow: Binding<String?> = .constant(nil)
  ) {
    self._viewModel = State(initialValue: viewModel)
    self._placeToShow = placeToShow
  }

  public var body: some View {
    Group {
      switch viewModel.state {
      case .loading:
        ProgressView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      case .loaded:
        if let tiles = viewModel.tiles {
          CampusExploreView(viewModel: viewModel, tiles: tiles, placeToShow: $placeToShow)
        }
      case .error(let message):
        ContentUnavailableView {
          Label(String(localized: "Map Unavailable", bundle: .module), systemImage: "map")
        } description: {
          Text(message)
        } actions: {
          Button(String(localized: "Try Again", bundle: .module)) {
            Task { await viewModel.fetchPlaces() }
          }
        }
      }
    }
    .scrollEdgeEffectStyle(.soft, for: .top)
    .task {
      if viewModel.state == .loading {
        await viewModel.fetchPlaces()
      } else {
        await viewModel.refreshIfNeeded()
      }
      // Today's menus change at midnight, even with the map left open.
      for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in () }) {
        await viewModel.refreshIfNeeded()
      }
    }
    .onChange(of: scenePhase) { _, phase in
      guard phase == .active else { return }
      Task { await viewModel.refreshIfNeeded() }
    }
  }
}

// MARK: - Previews

#Preview("Place Card") {
  let viewModel = CampusMapViewModel()
  viewModel.places = CampusPlace.mockList
  viewModel.state = .loaded
  return ScrollView {
    PlaceDetailView(place: .mock, viewModel: viewModel, onClose: {})
      .padding()
  }
}
