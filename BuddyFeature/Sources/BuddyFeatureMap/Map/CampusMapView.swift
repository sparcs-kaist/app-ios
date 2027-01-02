//
//  CampusMapView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import BuddyDomain
import FirebaseAnalytics
import TimetableUI

public struct CampusMapView: View {
  @State private var viewModel: CampusMapViewModelProtocol
  /// The ID of a place to open, cleared once it is.
  @Binding private var placeToShow: String?
  private let semester: Semester?
  private let timetable: Timetable?
  @Environment(\.scenePhase) private var scenePhase

  /// `semester` and `timetable` are the ones picked in the Timetable tab, whose classrooms the map
  /// can show.
  public init(
    _ viewModel: CampusMapViewModelProtocol = CampusMapViewModel(),
    placeToShow: Binding<String?> = .constant(nil),
    semester: Semester? = nil,
    timetable: Timetable? = nil
  ) {
    self._viewModel = State(initialValue: viewModel)
    self._placeToShow = placeToShow
    self.semester = semester
    self.timetable = timetable
  }

  public var body: some View {
    Group {
      switch viewModel.state {
      case .loading:
        ProgressView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      case .loaded:
        if let tiles = viewModel.tiles {
          CampusExploreView(
            viewModel: viewModel,
            tiles: tiles,
            semester: semester,
            timetable: timetable,
            placeToShow: $placeToShow
          )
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
    .timetableThemeFromSettings()
    .task {
      // One that failed is tried again on the way back to the tab.
      if viewModel.state != .loaded {
        await viewModel.fetchPlaces()
      } else {
        await viewModel.refreshIfNeeded()
      }
      // Today's menus change at midnight, even with the map left open.
      for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in () }) {
        await viewModel.refreshIfNeeded()
      }
    }
    .task { await viewModel.followLocation() }
    .onChange(of: scenePhase) { _, phase in
      guard phase == .active else { return }
      Task { await viewModel.refreshIfNeeded() }
    }
    .analyticsScreen(name: "Campus Map", class: String(describing: Self.self))
  }
}

// MARK: - Previews

#if DEBUG
#Preview("Place Card") {
  let viewModel = CampusMapViewModel()
  viewModel.places = CampusPlace.mockList
  viewModel.state = .loaded
  return ScrollView {
    PlaceDetailView(place: .mock, viewModel: viewModel)
      .padding()
  }
}
#endif
