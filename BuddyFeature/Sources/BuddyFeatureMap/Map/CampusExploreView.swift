//
//  CampusExploreView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import MapKit
import BuddyDomain

/// The Map tab: the campus map fills the screen, with the system's own pieces around it — the
/// navigation bar's search button, category chips under it, a row of place cards along the bottom
/// and a sheet for the place in focus.
struct CampusExploreView: View {
  let viewModel: CampusMapViewModelProtocol

  @State private var searchText = ""
  /// Search is this screen's own: a toolbar button that opens a field over the map. The system's
  /// minimised `searchable` looks the same but never reports being closed — its `isPresented`
  /// binding, its focus and the environment's `isSearching` all stay true — so the results could
  /// not be taken off the map again.
  @State private var isSearching = false
  @FocusState private var isSearchFocused: Bool
  @State private var filter: CampusPlaceFilter?
  @State private var selectedPlace: CampusPlace?
  @State private var position: MapCameraPosition = .kaist
  @State private var mapStyle: CampusMapStyle = .standard
  /// The least prominent priority shown; starts with the whole campus in view, as `.kaist` frames it.
  @State private var maxVisiblePriority = Self.maxPriority(forVisibleSpan: 0.012)
  /// Where the camera is. A plain reference, not observed: it changes on every frame of a pan or
  /// zoom, and nothing on screen depends on it.
  @State private var cameraTracker = CameraTracker()
  /// Where the camera was before a place was opened, to zoom back out to when its sheet closes.
  @State private var cameraBeforePlace: MapCamera?

  @Namespace private var mapScope

  /// How much of the screen a place's sheet takes while the map stays usable behind it.
  private static let cardFraction = CampusPlaceSheet.cardFraction
  /// Roughly what a leading sheet covers on a wide screen.
  private static let leadingSheetWidth: CGFloat = 380

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  var body: some View {
    GeometryReader { proxy in
      CampusMapContent(
        viewModel: viewModel,
        places: mapPlaces,
        position: $position,
        selection: selection,
        showsOLEVRoute: filter == .olev || selectedPlace?.category == .olevStop,
        style: mapStyle,
        scope: mapScope,
        onCameraChange: { camera, region in
          cameraTracker.camera = camera
          // Runs on every frame of a zoom, so only a change of level touches state, and that change
          // is animated so markers fade in and out rather than pop.
          let level = Self.maxPriority(forVisibleSpan: region.span.latitudeDelta)
          guard level != maxVisiblePriority else { return }
          withAnimation(.easeInOut(duration: 0.25)) { maxVisiblePriority = level }
        }
      )
      // Tells the map what the sheet covers, so a focused place lands in the part still showing:
      // the leading side on a wide screen, the bottom otherwise. The bars, the chips and the
      // cards it learns from the safe area.
      .safeAreaPadding(sheetInsets(in: proxy))
      .overlay(alignment: .topTrailing) {
        mapControls
      }
      .safeAreaInset(edge: .top, spacing: 0) {
        PlaceFilterChips(selection: $filter)
          .background {
            GeometryReader { filterProxy in
              Rectangle()
                .fill(.ultraThinMaterial)
                .frame(height: proxy.safeAreaInsets.top + filterProxy.size.height + 48)
                .mask {
                  VStack(spacing: 0) {
                    Color.black.frame(height: proxy.safeAreaInsets.top)
                    LinearGradient(
                      colors: [.black, .clear],
                      startPoint: .top,
                      endPoint: .bottom
                    )
                  }
                }
                .offset(y: -proxy.safeAreaInsets.top)
            }
            .allowsHitTesting(false)
          }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if selectedPlace == nil {
          carousel
        }
      }
    }
    // The map screen holds still under the keyboard; only search's own content makes room for it.
    .ignoresSafeArea(.keyboard)
    // Search is an overlay on the whole screen, which stays as it is underneath.
    .overlay {
      if isSearching {
        searchResults
      }
    }
    .navigationTitle(Text("Campus", bundle: .module))
    .toolbarTitleDisplayMode(.inlineLarge)
    .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    .toolbar {
      ToolbarItemGroup {
        Button(
          String(localized: "Map Style", bundle: .module),
          systemImage: mapStyle == .standard ? "map" : "globe.asia.australia.fill",
          action: toggleMapStyle
        )
        Button(String(localized: "My Location", bundle: .module), systemImage: "location.fill", action: showMyLocation)
      }

      // Search keeps a capsule of its own, always the trailing one.
      ToolbarSpacer(.fixed)

      ToolbarItem {
        Button(String(localized: "Search", bundle: .module), systemImage: "magnifyingglass") {
          withAnimation(.snappy) { isSearching = true }
        }
      }
    }
    // The search field takes the bar's place while it is open.
    .toolbar(isSearching ? .hidden : .visible, for: .navigationBar)
    .mapScope(mapScope)
    .onChange(of: filter) { _, filter in
      withAnimation {
        position = filter.map { .fitting(places(in: $0)) } ?? .kaist
      }
    }
    .sheet(
      isPresented: Binding(get: { selectedPlace != nil }, set: { if !$0 { closePlace() } })
    ) {
      if let place = selectedPlace {
        CampusPlaceSheet(
          selectedPlace: place,
          viewModel: viewModel,
          onSelectPlace: { show($0) },
          onClose: { closePlace() }
        )
      }
    }
  }

  // MARK: - State

  /// The map's marker selection and the sheet's place are one thing.
  private var selection: Binding<String?> {
    Binding {
      selectedPlace?.id
    } set: { id in
      if let id, let place = viewModel.place(id: id) {
        show(place)
      } else {
        closePlace()
      }
    }
  }

  /// Markers follow the chips: a category's places, or the campus landmarks, fewer of them the
  /// farther out the map is.
  private var mapPlaces: [CampusPlace] {
    var places = filter.map(places(in:)) ?? viewModel.landmarks.filter { $0.priority <= maxVisiblePriority }
    if let selectedPlace, !places.contains(selectedPlace) {
      places.append(selectedPlace)
    }
    return places
  }

  /// The cards along the bottom: the chosen category nearest first, otherwise the pinned places.
  private var carouselPlaces: [CampusPlace] {
    if let filter { return places(in: filter) }
    return viewModel.pinnedPlaces.isEmpty ? viewModel.nearby(limit: 6) : viewModel.pinnedPlaces
  }

  private func sheetInsets(in proxy: GeometryProxy) -> EdgeInsets {
    guard selectedPlace != nil else { return EdgeInsets() }
    if horizontalSizeClass == .regular {
      return EdgeInsets(top: 0, leading: Self.leadingSheetWidth, bottom: 0, trailing: 0)
    }
    let covered = proxy.size.height * Self.cardFraction - proxy.safeAreaInsets.bottom
    return EdgeInsets(top: 0, leading: 0, bottom: max(covered, 0), trailing: 0)
  }

  /// The least prominent `CampusPlace.priority` to show at a zoom: only the landmarks with the whole
  /// campus in view, then departments, then dorms and OLEV stops, and parking only close up.
  static func maxPriority(forVisibleSpan span: CLLocationDegrees) -> Int {
    switch span {
    case 0.009...: 1
    case 0.006...: 2
    case 0.003...: 3
    default: .max
    }
  }

  private func places(in filter: CampusPlaceFilter) -> [CampusPlace] {
    // Nearby is the handful around you, not the whole campus sorted by distance.
    viewModel.nearby(filter.categories, limit: filter == .nearby ? 12 : .max)
  }

  private func show(_ place: CampusPlace) {
    guard place != selectedPlace else { return }
    closeSearch()
    // Moving from one place to another keeps the camera from before the first.
    if selectedPlace == nil {
      cameraBeforePlace = cameraTracker.camera
    }
    withAnimation(.smooth(duration: 0.6)) {
      selectedPlace = place
      position = .focused(on: place)
    }
  }

  /// Closes the place's sheet and zooms back out to where the map was before it opened.
  private func closePlace() {
    guard selectedPlace != nil else { return }
    withAnimation(.smooth(duration: 0.6)) {
      selectedPlace = nil
      if let cameraBeforePlace {
        position = .camera(cameraBeforePlace)
      }
    }
    cameraBeforePlace = nil
  }

  // MARK: - Pieces

  /// The compass, shown once the map is turned. Map style and my-location are in the toolbar.
  private var mapControls: some View {
    MapCompass(scope: mapScope)
      .padding(.top, 10)
      .padding(.trailing, 12)
  }

  private var carousel: some View {
    ScrollView(.horizontal) {
      GlassEffectContainer(spacing: 10) {
        HStack(spacing: 10) {
          ForEach(carouselPlaces) { place in
            Button {
              show(place)
            } label: {
              PlaceCarouselCard(place: place, viewModel: viewModel)
            }
            .buttonStyle(.plain)
            .contextMenu {
              Button(
                viewModel.isPinned(place) ? String(localized: "Unpin", bundle: .module) : String(localized: "Pin", bundle: .module),
                systemImage: viewModel.isPinned(place) ? "pin.slash" : "pin"
              ) {
                withAnimation { viewModel.togglePin(place) }
              }
            }
          }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .scrollTargetLayout()
      }
    }
    .scrollTargetBehavior(.viewAligned)
    .scrollIndicators(.hidden)
  }

  private func toggleMapStyle() {
    withAnimation { mapStyle = mapStyle == .standard ? .satellite : .standard }
  }

  private func showMyLocation() {
    withAnimation {
      if let deviceLocation = viewModel.deviceLocation {
        position = .camera(MapCamera(centerCoordinate: deviceLocation.coordinate, distance: 900))
      } else {
        position = .kaist
      }
    }
  }

  private func closeSearch() {
    isSearchFocused = false
    withAnimation(.snappy) {
      isSearching = false
      searchText = ""
    }
  }

  /// The open search: a field and a close button where the navigation bar was, results below.
  private var searchResults: some View {
    VStack(spacing: 0) {
      GlassEffectContainer(spacing: 10) {
        HStack(spacing: 10) {
          HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
              .font(.body.weight(.medium))
              .foregroundStyle(.secondary)

            TextField(text: $searchText, prompt: Text("Search KAIST", bundle: .module)) {
              Text("Search", bundle: .module)
            }
            .focused($isSearchFocused)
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
          .frame(height: 48)
          .glassEffect(.regular.interactive(), in: .capsule)

          Button(action: closeSearch) {
            Image(systemName: "xmark")
              .font(.system(size: 17, weight: .medium))
              .frame(width: 48, height: 48)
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

      searchResultsList
    }
    // Edge to edge and behind the keyboard, so the keyboard slides over it instead of lifting it.
    .background {
      Rectangle()
        .fill(.regularMaterial)
        .ignoresSafeArea()
    }
    .onAppear { isSearchFocused = true }
    .transition(.opacity)
  }

  private var searchResultsList: some View {
    ScrollView {
      Group {
        if !searchText.isEmpty {
          PlaceSearchResults(viewModel: viewModel, query: searchText) { show($0) }
        } else if !viewModel.pinnedPlaces.isEmpty {
          VStack(alignment: .leading, spacing: 12) {
            MapSectionHeader(title: String(localized: "Pinned", bundle: .module))
            PlaceListCard(places: viewModel.pinnedPlaces, viewModel: viewModel) { show($0) }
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

/// Holds the latest camera without SwiftUI observing it.
private final class CameraTracker {
  var camera: MapCamera?
}

/// Owns presentation and scroll state so resizing the sheet does not invalidate the map.
private struct CampusPlaceSheet: View {
  /// The place as it was picked; `place` follows it in `viewModel.places` once its details load.
  let selectedPlace: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  let onSelectPlace: (CampusPlace) -> Void
  let onClose: () -> Void

  static let cardFraction: CGFloat = 0.42

  @State private var selectedDetent: PresentationDetent = .fraction(Self.cardFraction)
  @State private var hasScrolledDetails = false

  private var place: CampusPlace {
    viewModel.places.first { $0.id == selectedPlace.id } ?? selectedPlace
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        PlaceDetailView(
          place: place,
          viewModel: viewModel,
          showsHeader: false,
          showsDepartureEdgePeeks: selectedDetent == .large,
          onSelectPlace: onSelectPlace
        )
        // Keep nested horizontal carousels usable while the sheet's vertical scroll is locked.
        .environment(\.isScrollEnabled, true)
        // Resolve content colors consistently as the sheet transitions from glass to opaque.
        .environment(\.backgroundMaterial, nil)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
      }
      .scrollDisabled(selectedDetent != .large)
      .scrollEdgeEffectStyle(.hard, for: .top)
      .scrollEdgeEffectHidden(selectedDetent != .large || !hasScrolledDetails, for: .top)
      .scrollEdgeEffectStyle(.soft, for: .bottom)
      .onScrollGeometryChange(for: Bool.self) { geometry in
        geometry.contentOffset.y + geometry.contentInsets.top > 1
      } action: { _, isScrolled in
        hasScrolledDetails = isScrolled
      }
      .safeAreaBar(edge: .top, spacing: 0) {
        header
          .environment(\.backgroundMaterial, nil)
      }
      // Let the system manage the lower edge as the sheet and its safe area resize.
      .safeAreaBar(edge: .bottom, spacing: 0) {
        Color.clear.frame(height: 12).allowsHitTesting(false)
      }
      .id(place.id)
      .toolbar(.hidden, for: .navigationBar)
    }
    .onChange(of: place.id) { _, _ in
      hasScrolledDetails = false
    }
    .task(id: selectedPlace.id) {
      await viewModel.fetchDetails(of: selectedPlace)
    }
    .presentationDetents([.fraction(Self.cardFraction), .large], selection: $selectedDetent)
    .presentationBackgroundInteraction(.enabled(upThrough: .fraction(Self.cardFraction)))
    .presentationDragIndicator(.visible)
    // On a wide screen the sheet stands on the leading side, beside the map, not across it.
    .leadingPresentationPlacement()
  }

  private var header: some View {
    HStack(spacing: 12) {
      PlaceSheetTitle(title: place.displayName, subtitle: place.subtitle, floor: place.displayFloor)
        .padding(.leading, 8)
        .padding(.top, 8)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .id(place.id)

      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          ShareLink(item: place.shareText) {
            Image(systemName: "square.and.arrow.up")
              .font(.system(size: 17, weight: .medium))
              .foregroundStyle(.primary)
              .frame(width: 44, height: 44)
              .glassEffect(.regular.interactive(), in: .circle)
          }
          .accessibilityLabel(Text("Share", bundle: .module))

          Button(role: .close, action: onClose) {
            Image(systemName: "xmark")
              .font(.system(size: 17, weight: .semibold))
              .foregroundStyle(.primary)
              .frame(width: 44, height: 44)
              .glassEffect(.regular.interactive(), in: .circle)
          }
          .accessibilityLabel(Text("Close", bundle: .module))
        }
        .buttonStyle(.plain)
        .fixedSize()
      }
    }
    .padding(.horizontal)
    .padding(.top, 12)
    .padding(.bottom, 12)
  }

}

private extension View {
  /// Places a sheet on the leading side where the screen is wide enough; before iOS 27 there is
  /// no such placement and the sheet stays where the system puts it.
  @ViewBuilder
  func leadingPresentationPlacement() -> some View {
    if #available(iOS 27.0, *) {
      presentationPlacement(.leading)
    } else {
      self
    }
  }
}
