//
//  PlaceCarousel.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import TipKit
import BuddyDomain

/// The row of place cards along the bottom of the map. Pulled back past its first card and let go, it
/// opens the list of places. A view of its own, so that following the pull leaves the map alone.
struct PlaceCarousel: View {
  let places: [CampusPlace]
  let viewModel: CampusMapViewModelProtocol
  /// The user's lectures at each place, by its ID, where they are what the row is about.
  var lectures: [String: [Lecture]] = [:]
  let onSelect: (CampusPlace) -> Void
  let onShowAll: () -> Void

  /// How far back past its start the row is.
  @State private var pull: CGFloat = 0
  /// Whether letting go opens the list.
  @State private var isTaut = false
  @State private var isHeld = false
  @State private var haptics = PullHaptics()

  /// The row gives less the further it is pulled: this takes about twice as much of a finger.
  private static let threshold: CGFloat = 56

  var body: some View {
    VStack(spacing: 0) {
      // In line rather than a popover, which would take the very pull it asks for.
      TipView(PlacesListTip(), arrowEdge: .bottom)
        .padding(.horizontal)
      cards
    }
  }

  private var cards: some View {
    ScrollView(.horizontal) {
      GlassEffectContainer(spacing: 10) {
        HStack(spacing: 10) {
          ForEach(places) { place in
            card(for: place)
          }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .scrollTargetLayout()
      }
    }
    .scrollTargetBehavior(.viewAligned)
    .scrollIndicators(.hidden)
    // Few cards leave nothing to scroll, but can still be pulled.
    .scrollBounceBehavior(.always, axes: .horizontal)
    .overlay(alignment: .leading) { pullIndicator }
    .onScrollPhaseChange { _, phase in
      isHeld = phase == .interacting
      if phase == .tracking || phase == .interacting { haptics.prepare() }
      guard !isHeld else { return }
      let opens = isTaut
      isTaut = false
      haptics.release()
      if opens { showAll() }
    }
    .onScrollGeometryChange(for: CGFloat.self) { geometry in
      max(-geometry.contentOffset.x - geometry.contentInsets.leading, 0)
    } action: { _, pull in
      self.pull = pull
      // A flick that runs into the start isn't a pull.
      guard isHeld else { return }
      isTaut = pull >= Self.threshold
      haptics.pull(to: pull / Self.threshold)
    }
  }

  private func showAll() {
    PlacesListTip().invalidate(reason: .actionPerformed)
    onShowAll()
  }

  private func card(for place: CampusPlace) -> some View {
    Button {
      onSelect(place)
    } label: {
      PlaceCarouselCard(place: place, viewModel: viewModel, lectures: lectures[place.id] ?? [])
    }
    .buttonStyle(.plain)
    .accessibilityAction(named: Text("Show Pinned and Nearby Places", bundle: .module), showAll)
    // A card says whether its place is open, which only the place's details know.
    .onScrollVisibilityChange(threshold: 0.1) { isVisible in
      guard isVisible else { return }
      Task { await viewModel.loadDetails(for: place) }
    }
    .contextMenu {
      Button(
        viewModel.isPinned(place) ? String(localized: "Unpin", bundle: .module) : String(localized: "Pin", bundle: .module),
        systemImage: viewModel.isPinned(place) ? "pin.slash" : "pin"
      ) {
        withAnimation { viewModel.togglePin(place) }
      }
    }
  }

  /// Grows in the gap the pull opens, and fills in once letting go opens the list.
  private var pullIndicator: some View {
    let progress = min(pull / Self.threshold, 1)
    return Image(systemName: "list.bullet")
      .font(.system(size: 17, weight: .semibold))
      .foregroundStyle(isTaut ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
      .frame(width: 44, height: 44)
      .glassEffect(isTaut ? .regular.tint(.accentColor) : .regular, in: .circle)
      .scaleEffect(isTaut ? 1.1 : 0.4 + 0.6 * progress)
      .opacity(progress)
      .animation(.snappy(duration: 0.2), value: isTaut)
      .padding(.leading)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
