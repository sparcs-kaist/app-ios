//
//  CampusDirectionsSheet.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain

/// Directions over the map that draws them: how to travel, the two ends, and how long it takes.
struct CampusDirectionsSheet: View {
  @Binding var directions: CampusDirections
  let state: CampusItineraryState
  let viewModel: CampusMapViewModelProtocol
  let onClose: () -> Void

  @Environment(\.openURL) private var openURL
  @State private var editedEnd: CampusDirections.End?
  @AppStorage(CampusMapAppearance.storageKey) private var appearance: CampusMapAppearance = .standard
  @AppStorage(CampusMapStyle.storageKey) private var style: CampusMapStyle = .standard

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Picker(String(localized: "Travel Mode", bundle: .module), selection: $directions.mode) {
          ForEach(CampusTravelMode.allCases, id: \.self) { mode in
            Text(mode.title).tag(mode)
          }
        }
        .pickerStyle(.segmented)

        ends
        result
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 16)
    }
    .scrollBounceBehavior(.basedOnSize)
    .safeAreaBar(edge: .top, spacing: 0) { header }
    .sheet(item: $editedEnd) { end in
      DirectionsStopPicker(end: end, viewModel: viewModel) { stop in
        directions.set(stop, as: end)
      }
      .preferredColorScheme(appearance.colorScheme(in: style))
    }
  }

  private var header: some View {
    HStack {
      Text("Directions", bundle: .module)
        .font(.title2.weight(.bold))
        .accessibilityAddTraits(.isHeader)
        .padding(.leading, 8)
      Spacer()
      Button(role: .close, action: onClose) {
        Image(systemName: "xmark")
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(.primary)
          .frame(width: 44, height: 44)
          .glassEffect(.regular.interactive(), in: .circle)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Close", bundle: .module))
    }
    .padding(.horizontal)
    .padding(.vertical, 12)
  }

  // MARK: - Ends

  private var ends: some View {
    HStack(spacing: 8) {
      VStack(spacing: 0) {
        endRow(.start, title: String(localized: "Start", bundle: .module), stop: directions.start)
        Divider().padding(.leading, 34)
        endRow(.destination, title: String(localized: "Destination", bundle: .module), stop: directions.destination)
      }

      Button {
        withAnimation(.snappy) { directions.swapEnds() }
      } label: {
        Image(systemName: "arrow.up.arrow.down")
          .font(.body.weight(.semibold))
          .foregroundStyle(.indigo)
          .frame(width: 44, height: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Swap Start and Destination", bundle: .module))
    }
    .padding(.leading, 14)
    .padding(.trailing, 6)
    .background(.fill.quaternary, in: .rect(cornerRadius: 22, style: .continuous))
  }

  private func endRow(_ end: CampusDirections.End, title: String, stop: CampusDirections.Stop) -> some View {
    Button {
      editedEnd = end
    } label: {
      HStack(spacing: 12) {
        Image(systemName: stop == .currentLocation ? "location.fill" : end == .start ? "circle.circle" : "mappin")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.indigo)
          .frame(width: 22)
          .accessibilityHidden(true)
        Text(viewModel.name(of: stop))
          .font(.body.weight(.medium))
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(verbatim: "\(title), \(viewModel.name(of: stop))"))
  }

  // MARK: - Result

  @ViewBuilder
  private var result: some View {
    switch state {
    case .finding:
      ProgressView()
        .frame(maxWidth: .infinity, minHeight: 52)
    case .found(.walk(let walk)):
      TimelineView(.everyMinute) { context in
        summary(walk.duration) {
          Text(walk.distance.distanceText)
          Text(verbatim: "·")
          Text("Arrive at \(timeText(context.date + TimeInterval(walk.minutes * 60)))", bundle: .module)
        }
      }
    case .found(.olev(let trip)):
      VStack(alignment: .leading, spacing: 12) {
        summary(trip.arrives.timeIntervalSince(trip.leaves)) {
          Text("Leave by \(timeText(trip.leaves))", bundle: .module)
          Text(verbatim: "·")
          Text("Arrive at \(timeText(trip.arrives))", bundle: .module)
        }
        olevSteps(trip)
      }
    case .noLocation:
      if let problem = viewModel.locationProblem {
        HStack {
          message(problem.message)
          Spacer()
          if problem.isSolvedInSettings {
            Button(String(localized: "Settings", bundle: .module)) { openURL(.appSettings) }
              .font(.subheadline.weight(.semibold))
          }
        }
        .padding(.trailing, 8)
      } else {
        ProgressView()
          .frame(maxWidth: .infinity, minHeight: 52)
      }
    case .notFound:
      message(directions.mode == .olev
        ? String(localized: "No OLEV for this trip", bundle: .module)
        : String(localized: "No route found", bundle: .module))
    case .failed:
      HStack {
        message(String(localized: "Directions Unavailable", bundle: .module))
        Spacer()
        Button(String(localized: "Try Again", bundle: .module)) { directions.attempt += 1 }
          .font(.subheadline.weight(.semibold))
      }
      .padding(.trailing, 8)
    }
  }

  private func summary(_ duration: TimeInterval, @ViewBuilder details: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(duration.travelTimeText)
        .font(.title.weight(.bold))
      HStack(spacing: 4) { details() }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
    .padding(.horizontal, 8)
  }

  private func olevSteps(_ trip: OLEVTrip) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      step("figure.walk", String(localized: "Walk \(trip.walkToStop.duration.travelTimeText)", bundle: .module))
      step(
        "bus.fill", tint: .blue,
        String(localized: "\(timeText(trip.ride.departs)) Board at \(viewModel.olevStopName(trip.ride.boardingStop))", bundle: .module)
      )
      step(
        "arrow.down.right.circle.fill", tint: .blue,
        String(localized: "\(timeText(trip.ride.arrives)) Get off at \(viewModel.olevStopName(trip.ride.alightingStop))", bundle: .module)
      )
      step("figure.walk", String(localized: "Walk \(trip.walkFromStop.duration.travelTimeText)", bundle: .module))
    }
    .padding(.horizontal, 8)
  }

  /// Blue is the shuttle's colour.
  private func step(_ symbolName: String, tint: Color = .indigo, _ text: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: symbolName)
        .foregroundStyle(tint)
        .frame(width: 22)
        .accessibilityHidden(true)
      Text(text)
    }
    .font(.subheadline.weight(.medium))
  }

  private func message(_ text: String) -> some View {
    Text(text)
      .font(.subheadline)
      .foregroundStyle(.secondary)
      .frame(minHeight: 52)
      .padding(.horizontal, 8)
  }

  private func timeText(_ date: Date) -> String {
    date.koreaTimeString
  }
}

/// Picks one end of the directions: the user's location, a pinned or nearby place, or any other by
/// searching.
private struct DirectionsStopPicker: View {
  let end: CampusDirections.End
  let viewModel: CampusMapViewModelProtocol
  let onPick: (CampusDirections.Stop) -> Void

  @State private var query = ""
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          if query.isEmpty {
            currentLocation
            section(String(localized: "Pinned", bundle: .module), places: viewModel.pinnedPlaces)
            section(String(localized: "Nearby", bundle: .module), places: viewModel.nearby(limit: 12))
          } else {
            PlaceSearchResults(viewModel: viewModel, query: query) { pick(.place($0.id)) }
          }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .contentWidth()
      }
      .scrollDismissesKeyboard(.immediately)
      .searchable(
        text: $query,
        placement: .navigationBarDrawer(displayMode: .always),
        prompt: Text("Search places or codes", bundle: .module)
      )
      .navigationTitle(end == .start ? Text("Start", bundle: .module) : Text("Destination", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
    }
    .dismissesOnDeepLink()
  }

  private var currentLocation: some View {
    Button {
      pick(.currentLocation)
    } label: {
      HStack(spacing: 12) {
        Image(systemName: "location.fill")
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(.white)
          .frame(width: 40, height: 40)
          .background(Color.indigo.gradient, in: .circle)
          .accessibilityHidden(true)
        Text("My Location", bundle: .module)
          .font(.body.weight(.semibold))
        Spacer()
      }
      .padding(14)
      .background(.fill.quaternary, in: .rect(cornerRadius: 22, style: .continuous))
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }

  @ViewBuilder
  private func section(_ title: String, places: [CampusPlace]) -> some View {
    if !places.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        MapSectionHeader(title: title)
        PlaceListCard(places: places, viewModel: viewModel) { pick(.place($0.id)) }
      }
    }
  }

  private func pick(_ stop: CampusDirections.Stop) {
    onPick(stop)
    dismiss()
  }
}
