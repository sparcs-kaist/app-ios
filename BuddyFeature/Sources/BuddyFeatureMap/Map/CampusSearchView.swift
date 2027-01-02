//
//  CampusSearchView.swift
//  BuddyFeatureMap
//
//  Created by Hyunwoo Choe on 03/01/2027.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import Factory

/// The map's open search: a field and a close button where the search bar was, results below. A view of
/// its own, so that typing leaves the map, its markers and its cards alone.
struct CampusSearchView: View {
  let viewModel: CampusMapViewModelProtocol
  /// The map's, which ends it when something else closes the search.
  var isFocused: FocusState<Bool>.Binding
  let onClose: () -> Void
  let onSelect: (CampusPlace) -> Void

  @State private var searchText = ""
  @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  /// As high as the bar it takes the place of.
  static let barHeight: CGFloat = 48

  var body: some View {
    VStack(spacing: 0) {
      GlassEffectContainer(spacing: 10) {
        HStack(spacing: 10) {
          HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
              .font(.body.weight(.medium))
              .foregroundStyle(.secondary)

            TextField(text: $searchText, prompt: Text("Search places or codes", bundle: .module)) {
              Text("Search", bundle: .module)
            }
            .focused(isFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()

            if !searchText.isEmpty {
              Button {
                searchText = ""
              } label: {
                Image(systemName: "xmark.circle.fill")
                  .foregroundStyle(.secondary)
              }
              .buttonStyle(.plain)
              .accessibilityLabel(Text("Clear", bundle: .module))
            }
          }
          .padding(.horizontal, 14)
          .frame(height: Self.barHeight)
          .glassEffect(.regular.interactive(), in: .capsule)

          Button(action: onClose) {
            Image(systemName: "xmark")
              .font(.system(size: 17, weight: .medium))
              .frame(width: Self.barHeight, height: Self.barHeight)
              .contentShape(.circle)
          }
          .buttonStyle(.plain)
          .glassEffect(.regular.interactive(), in: .circle)
          .accessibilityLabel(Text("Close", bundle: .module))
        }
      }
      .padding(.horizontal)
      .padding(.top, 6)
      .padding(.bottom, 8)

      results
    }
    // Edge to edge and behind the keyboard, so the keyboard slides over it instead of lifting it.
    .background {
      Rectangle()
        .fill(.regularMaterial)
        .ignoresSafeArea()
    }
    .onAppear { isFocused.wrappedValue = true }
  }

  private var results: some View {
    ScrollView {
      Group {
        if !searchText.isEmpty {
          PlaceSearchResults(viewModel: viewModel, query: searchText) { place in
            analyticsService?.logEvent(CampusMapViewEvent.searchResultOpened)
            onSelect(place)
          }
        } else if !viewModel.pinnedPlaces.isEmpty {
          VStack(alignment: .leading, spacing: 12) {
            MapSectionHeader(title: String(localized: "Pinned", bundle: .module))
            PlaceListCard(places: viewModel.pinnedPlaces, viewModel: viewModel, onSelect: onSelect)
          }
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 12)
      .contentWidth()
    }
    .scrollDismissesKeyboard(.immediately)
  }
}
