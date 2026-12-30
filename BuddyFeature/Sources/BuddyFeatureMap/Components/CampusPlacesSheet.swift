//
//  CampusPlacesSheet.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain

/// The pinned places, in an order of the user's own, and the nearest of the rest.
struct CampusPlacesSheet: View {
  let viewModel: CampusMapViewModelProtocol
  let onSelect: (CampusPlace) -> Void
  let onClose: () -> Void

  @State private var editMode: EditMode = .inactive

  private static let nearbyLimit = 20

  var body: some View {
    let pinned = viewModel.pinnedPlaces
    List {
      Section {
        ForEach(pinned) { row(for: $0) }
          .onMove { source, destination in
            var ids = pinned.map(\.id)
            ids.move(fromOffsets: source, toOffset: destination)
            viewModel.reorderPins(ids)
          }
        if pinned.isEmpty {
          Text("Places you pin appear here.", bundle: .module)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .listRowBackground(rowBackground)
        }
      } header: {
        HStack {
          sectionTitle(Text("Pinned", bundle: .module))
          Spacer()
          if pinned.count > 1 {
            EditButton()
              .font(.subheadline)
          }
        }
      }

      Section {
        ForEach(nearby(besides: pinned)) { row(for: $0) }
      } header: {
        sectionTitle(Text("Nearby", bundle: .module))
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .contentMargins(.top, 0, for: .scrollContent)
    .environment(\.editMode, $editMode)
    .safeAreaBar(edge: .top, spacing: 0) { header }
    .onChange(of: pinned.count) { _, count in
      // The button that ends it is gone.
      if count < 2 { editMode = .inactive }
    }
  }

  private func nearby(besides pinned: [CampusPlace]) -> [CampusPlace] {
    let nearest = viewModel.nearby(limit: pinned.count + Self.nearbyLimit)
    return Array(nearest.filter { !viewModel.isPinned($0) }.prefix(Self.nearbyLimit))
  }

  private var rowBackground: some View {
    Rectangle().fill(.fill.quaternary)
  }

  private func sectionTitle(_ title: Text) -> some View {
    title
      .font(.title3.weight(.bold))
      .foregroundStyle(Color.primary)
      .textCase(nil)
  }

  private func row(for place: CampusPlace) -> some View {
    let isPinned = viewModel.isPinned(place)
    return HStack(spacing: 8) {
      Button {
        onSelect(place)
      } label: {
        PlaceRow(place: place, viewModel: viewModel, showsPin: false)
      }
      .buttonStyle(.plain)

      Button {
        withAnimation { viewModel.togglePin(place) }
      } label: {
        Image(systemName: isPinned ? "pin.fill" : "pin")
          .foregroundStyle(isPinned ? Color.orange : Color.secondary)
          .frame(width: 44, height: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.borderless)
      .accessibilityLabel(isPinned ? Text("Unpin", bundle: .module) : Text("Pin", bundle: .module))
    }
    .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 6))
    .listRowBackground(rowBackground)
    // A row says whether its place is open, which only the place's details know.
    .task { await viewModel.loadDetails(for: place) }
  }

  private var header: some View {
    HStack {
      Text("Places", bundle: .module)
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
}
