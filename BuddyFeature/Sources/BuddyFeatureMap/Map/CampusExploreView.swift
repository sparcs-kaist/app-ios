//
//  CampusExploreView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import Factory

/// The Map tab: the campus map fills the screen, with a search bar and the location button over its
/// top, category chips under them, a row of place cards along the bottom and a sheet for the place
/// in focus.
struct CampusExploreView: View {
  let viewModel: CampusMapViewModelProtocol
  let tiles: CampusMapTiles
  /// The semester picked in the Timetable tab, and its timetable once that has loaded.
  let semester: Semester?
  let timetable: Timetable?
  /// The ID of a place asked for elsewhere in the app, cleared once it shows.
  @Binding var placeToShow: String?

  @State private var searchText = ""
  /// Search is this screen's own: a bar that opens a field over the map. The system's
  /// minimised `searchable` looks the same but never reports being closed — its `isPresented`
  /// binding, its focus and the environment's `isSearching` all stay true — so the results could
  /// not be taken off the map again.
  @State private var isSearching = false
  @FocusState private var isSearchFocused: Bool
  @State private var filter: CampusPlaceFilter?
  /// The ID alone: the place itself gains its details while its sheet is open.
  @State private var selectedPlaceID: String?
  /// Set while the sheet lists the pinned and nearby places.
  @State private var isShowingPlaces = false
  @State private var camera: CampusMapCamera = .campus
  /// Set while the sheet shows directions rather than the selected place.
  @State private var directions: CampusDirections?
  @State private var itineraryState: CampusItineraryState = .finding
  /// What `itineraryState` is about.
  @State private var followedDirections: CampusDirections?
  /// Set when the user asked to be shown before the location was known.
  @State private var isAwaitingLocation = false
  @State private var locationProblem: CampusLocationProblem?
  /// Whether the user is in the middle of writing a review on one of the sheets.
  @State private var isDraftingReview = false

  /// How much of the screen a place's sheet takes while the map stays usable behind it.
  private static let cardFraction = CampusPlaceSheet.cardFraction
  /// Roughly what a leading sheet covers on a wide screen.
  private static let leadingSheetWidth: CGFloat = 380

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.colorScheme) private var systemColorScheme
  @Environment(\.openURL) private var openURL
  @AppStorage(CampusMapAppearance.storageKey) private var appearance: CampusMapAppearance = .standard
  @AppStorage(CampusMapStyle.storageKey) private var style: CampusMapStyle = .standard
  @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  var body: some View {
    GeometryReader { proxy in
      CampusMapContent(
        viewModel: viewModel,
        tiles: tiles,
        places: mapPlaces,
        camera: camera,
        selection: selection,
        showsOLEVRoute: directions == nil && (filter == .olev || selectedPlace?.category == .olevStop),
        directions: directions == nil ? [] : itineraryState.itinerary.map(viewModel.lines) ?? [],
        showsAllPlaces: filter != nil,
        lectures: lectures
      )
      // Tells the map what the sheet covers, so a focused place lands in the part still showing:
      // the leading side on a wide screen, the bottom otherwise. The bars, the chips and the
      // cards it learns from the safe area.
      .safeAreaPadding(sheetInsets(in: proxy))
      .safeAreaInset(edge: .top, spacing: 0) {
        VStack(spacing: 0) {
          searchBar
          PlaceFilterChips(selection: $filter, semester: semester)
        }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if !isSheetPresented {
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
    // What lies on the map is light or dark with it. The tab bar adapts to it by itself, and keeps
    // its tint only when left to.
    .environment(\.colorScheme, appearance.colorScheme(in: style) ?? systemColorScheme)
    .toolbarColorScheme(appearance.colorScheme(in: style), for: .navigationBar)
    .toolbar(.hidden, for: .navigationBar)
    .onChange(of: filter) { _, filter in
      if let filter { analyticsService?.logEvent(CampusMapViewEvent.filterSelected(filter)) }
      camera = filter.map { .fitting(places(in: $0)) } ?? .campus
    }
    // Another semester or timetable was picked, or this one arrived, with its classes on the map.
    // Sorted, as the nearest first would change with every step.
    .onChange(of: filter == .classes ? places(in: .classes).map(\.id).sorted() : nil) { old, new in
      guard old != nil, new != nil, !isSheetPresented else { return }
      camera = .fitting(places(in: .classes))
    }
    // One the saved map lacks shows once the current places are here. None takes the place of an
    // unfinished review.
    .onChange(of: isDraftingReview ? nil : placeToShow.flatMap(viewModel.place)?.id, initial: true) { _, id in
      guard let id, let place = viewModel.place(id: id) else { return }
      placeToShow = nil
      directions = nil
      show(place)
    }
    .onChange(of: viewModel.currentLocation == nil) { _, isUnknown in
      if !isUnknown, isAwaitingLocation { showMyLocation() }
    }
    // Or why it can't be had, rather than leaving the button without an answer.
    .onChange(of: viewModel.locationProblem) { _, problem in
      if problem != nil, isAwaitingLocation { showMyLocation() }
    }
    // A link or notification opens something under these sheets otherwise. Whatever is on top of them
    // goes too, so not while that is an unfinished review.
    .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { notification in
      // A place's own link puts that place on the sheet instead.
      if case .campusPlace = notification.object as? DeepLink { return }
      if !isDraftingReview { closeSheet() }
    }
    .onChange(of: isSheetPresented) { _, isPresented in
      if isPresented {
        // Whoever opens something meanwhile no longer waits to be shown where they are.
        isAwaitingLocation = false
      } else {
        isDraftingReview = false
      }
    }
    .alert(
      locationProblem?.title ?? "",
      isPresented: Binding(get: { locationProblem != nil }, set: { if !$0 { locationProblem = nil } }),
      presenting: locationProblem
    ) { problem in
      if problem.isSolvedInSettings {
        Button(String(localized: "Settings", bundle: .module)) { openURL(.appSettings) }
        Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
      } else {
        Button(String(localized: "OK", bundle: .module)) { }
      }
    } message: { problem in
      Text(problem.message)
    }
    .task(id: selectedPlaceID) {
      if let selectedPlace { await viewModel.loadDetails(for: selectedPlace) }
    }
    .task(id: directionsRequest) { await followDirections() }
    .sheet(isPresented: Binding(get: { isSheetPresented }, set: { if !$0 { closeSheet() } })) {
      Group {
        if let directions {
          CampusDirectionsSheet(
            directions: Binding(get: { self.directions ?? directions }, set: { self.directions = $0 }),
            state: itineraryState,
            viewModel: viewModel,
            onClose: closeDirections
          )
          .campusSheet()
          .preferredColorScheme(appearance.colorScheme(in: style))
        } else if let place = selectedPlace {
          CampusPlaceSheet(
            place: place,
            viewModel: viewModel,
            onSelectPlace: { show($0) },
            onDirections: { showDirections(to: place) },
            onClose: closeSheet
          )
          .preferredColorScheme(appearance.colorScheme(in: style))
        } else if isShowingPlaces {
          CampusPlacesSheet(viewModel: viewModel, onSelect: { show($0) }, onClose: closeSheet)
            .campusSheet()
            .preferredColorScheme(appearance.colorScheme(in: style))
        }
      }
      .environment(\.isDraftingReview, $isDraftingReview)
    }
  }

  // MARK: - State

  private var selectedPlace: CampusPlace? {
    selectedPlaceID.flatMap(viewModel.place)
  }

  private var isSheetPresented: Bool {
    directions != nil || selectedPlace != nil || isShowingPlaces
  }

  /// The map's marker selection and the sheet's place are one thing.
  private var selection: Binding<String?> {
    Binding {
      directions.map(\.highlightedPlaceID) ?? selectedPlaceID
    } set: { id in
      // A stray tap shouldn't throw away the directions.
      guard directions == nil else { return }
      if let id, let place = viewModel.place(id: id) {
        show(place)
      } else {
        withAnimation { selectedPlaceID = nil }
      }
    }
  }

  /// Markers follow the chips: a category's places, or every place, the lesser ones appearing as
  /// the map is zoomed in.
  private var mapPlaces: [CampusPlace] {
    var places = filter.map(places(in:)) ?? viewModel.places
    let focused = directions.map { [$0.start.placeID, $0.destination.placeID] } ?? [selectedPlaceID]
    for place in focused.compactMap({ $0.flatMap(viewModel.place) }) where !places.contains(place) {
      places.append(place)
    }
    return places
  }

  /// The cards along the bottom: the chosen category nearest first, otherwise the pinned places
  /// and then the nearest of the rest.
  private var carouselPlaces: [CampusPlace] {
    if let filter { return places(in: filter) }
    let pinned = viewModel.pinnedPlaces
    let nearby = viewModel.nearby(limit: pinned.count + 6).filter { !viewModel.isPinned($0) }
    return pinned + nearby.prefix(6)
  }

  /// The lectures in each building, by its ID, while the map is about them.
  private var lectures: [String: [Lecture]] {
    filter == .classes ? viewModel.lecturesByBuilding(in: timetable) : [:]
  }

  private func sheetInsets(in proxy: GeometryProxy) -> EdgeInsets {
    guard isSheetPresented else { return EdgeInsets() }
    if horizontalSizeClass == .regular {
      return EdgeInsets(top: 0, leading: Self.leadingSheetWidth, bottom: 0, trailing: 0)
    }
    // The sheet's fraction is of the whole screen, bars and all.
    let height = proxy.safeAreaInsets.top + proxy.size.height + proxy.safeAreaInsets.bottom
    let covered = height * Self.cardFraction - proxy.safeAreaInsets.bottom
    return EdgeInsets(top: 0, leading: 0, bottom: max(covered, 0), trailing: 0)
  }

  private func places(in filter: CampusPlaceFilter) -> [CampusPlace] {
    guard filter == .classes else { return viewModel.nearby(filter.categories, limit: .max) }
    let lectures = viewModel.lecturesByBuilding(in: timetable)
    return viewModel.nearby(limit: .max).filter { lectures[$0.id] != nil }
  }

  private func show(_ place: CampusPlace) {
    if place.id != selectedPlaceID { analyticsService?.logEvent(CampusMapViewEvent.placeOpened(place.category)) }
    closeSearch()
    // One already open may have been dragged out of sight.
    withAnimation {
      selectedPlaceID = place.id
      isShowingPlaces = false
      camera = .focused(on: place)
    }
  }

  private func closeSheet() {
    withAnimation {
      directions = nil
      selectedPlaceID = nil
      isShowingPlaces = false
    }
  }

  // MARK: - Directions

  private struct DirectionsRequest: Equatable {
    let directions: CampusDirections?
    /// Nil unless going by shuttle.
    let timetable: OLEVTimetableState?
    /// Where the user is, if that is one of the ends.
    let area: [Int]?
  }

  /// A ride asked for before the timetable arrived is looked for again once it has, or hasn't, and a way from
  /// the user's location once they have moved on.
  private var directionsRequest: DirectionsRequest {
    DirectionsRequest(
      directions: directions,
      timetable: directions?.mode == .olev ? viewModel.olevTimetableState : nil,
      area: [directions?.start, directions?.destination].contains(.currentLocation) ? viewModel.currentArea : nil
    )
  }

  private func showDirections(to place: CampusPlace) {
    analyticsService?.logEvent(CampusMapViewEvent.directionsOpened)
    itineraryState = .finding
    withAnimation { directions = CampusDirections(destination: .place(place.id)) }
  }

  /// Back to the place they were asked from.
  private func closeDirections() {
    withAnimation { directions = nil }
    if let selectedPlace { camera = .focused(on: selectedPlace) }
  }

  /// Finds the way asked for, and the next bus once it is too late for the one found.
  private func followDirections() async {
    guard let directions else { return }
    // One the user has only moved along stays on screen, and the map where it is.
    var isFirst = followedDirections != directions || itineraryState.itinerary == nil
    followedDirections = directions
    if isFirst { itineraryState = .finding }
    repeat {
      let state = await findItinerary(for: directions)
      // The user may have asked for something else, or closed the directions, by now.
      guard !Task.isCancelled else { return }
      itineraryState = state
      if isFirst, let itinerary = state.itinerary {
        analyticsService?.logEvent(CampusMapViewEvent.directionsFound(directions.mode))
        camera = .fitting(viewModel.lines(of: itinerary))
      }
      isFirst = false

      guard case .olev(let trip) = state.itinerary else { return }
      try? await Task.sleep(for: .seconds(max(trip.leaves.timeIntervalSinceNow, 0) + 1))
    } while !Task.isCancelled
  }

  private func findItinerary(for directions: CampusDirections) async -> CampusItineraryState {
    if [directions.start, directions.destination].contains(.currentLocation), viewModel.currentLocation == nil { return .noLocation }
    guard let start = viewModel.point(of: directions.start), let end = viewModel.point(of: directions.destination) else {
      return .notFound
    }
    do {
      switch directions.mode {
      case .walk: return try await viewModel.walk(from: start, to: end).map { .found(.walk($0)) } ?? .notFound
      case .olev:
        switch viewModel.olevTimetableState {
        case .loading: return .finding
        case .failed: return .failed
        case .loaded: return try await viewModel.olevTrip(from: start, to: end).map { .found(.olev($0)) } ?? .notFound
        }
      }
    } catch {
      return .failed
    }
  }

  // MARK: - Pieces

  /// What search and its bar share, so the field opens right where the bar was.
  private static let searchBarHeight: CGFloat = 48

  private var searchBar: some View {
    GlassEffectContainer(spacing: 10) {
      HStack(spacing: 10) {
        Button {
          analyticsService?.logEvent(CampusMapViewEvent.searchOpened)
          withAnimation(.snappy) { isSearching = true }
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
              .font(.body.weight(.medium))
            Text("Search places or codes", bundle: .module)
              .lineLimit(1)
            Spacer(minLength: 0)
          }
          .foregroundStyle(.secondary)
          .padding(.horizontal, 14)
          .frame(height: Self.searchBarHeight)
          .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)

        Button {
          analyticsService?.logEvent(CampusMapViewEvent.locationButtonTapped)
          showMyLocation()
        } label: {
          Image(systemName: "location.fill")
            .font(.system(size: 17, weight: .medium))
            .frame(width: Self.searchBarHeight, height: Self.searchBarHeight)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text("My Location", bundle: .module))
      }
    }
    .padding(.horizontal)
    .padding(.top, 6)
    .padding(.bottom, 2)
    // The open search has a field of its own in the same place.
    .opacity(isSearching ? 0 : 1)
  }

  @ViewBuilder
  private var carousel: some View {
    let places = carouselPlaces
    if filter == .classes, places.isEmpty {
      // Not before the timetable is here to tell.
      if let semester, timetable != nil {
        Text("No classrooms for \(semester.description)", bundle: .module)
          .font(.subheadline.weight(.medium))
          .padding(.horizontal, 18)
          .padding(.vertical, 12)
          .glassEffect(.regular, in: .capsule)
          .padding(.vertical, 8)
      }
    } else {
      PlaceCarousel(
        places: places,
        viewModel: viewModel,
        lectures: lectures,
        onSelect: { show($0) }
      ) {
        withAnimation { isShowingPlaces = true }
      }
    }
  }

  private func showMyLocation() {
    isAwaitingLocation = false
    if let location = viewModel.currentLocation {
      camera = .location(location.coordinate)
    } else if let problem = viewModel.locationProblem {
      // No alert shows over a sheet.
      closeSheet()
      locationProblem = problem
    } else {
      isAwaitingLocation = true
    }
  }

  private func closeSearch() {
    isSearchFocused = false
    withAnimation(.snappy) {
      isSearching = false
      searchText = ""
    }
  }

  /// The open search: a field and a close button where the search bar was, results below.
  private var searchResults: some View {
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
          .frame(height: Self.searchBarHeight)
          .glassEffect(.regular.interactive(), in: .capsule)

          Button(action: closeSearch) {
            Image(systemName: "xmark")
              .font(.system(size: 17, weight: .medium))
              .frame(width: Self.searchBarHeight, height: Self.searchBarHeight)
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
          PlaceSearchResults(viewModel: viewModel, query: searchText) { place in
            analyticsService?.logEvent(CampusMapViewEvent.searchResultOpened)
            show(place)
          }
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

/// Owns presentation and scroll state so resizing the sheet does not invalidate the map.
private struct CampusPlaceSheet: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  let onSelectPlace: (CampusPlace) -> Void
  let onDirections: () -> Void
  let onClose: () -> Void

  static let cardFraction: CGFloat = 0.42

  @State private var selectedDetent: PresentationDetent = .fraction(Self.cardFraction)
  @State private var hasScrolledDetails = false
  @State private var scrollPosition = ScrollPosition(edge: .top)

  var body: some View {
    NavigationStack {
      ScrollView {
        PlaceDetailView(
          place: place,
          viewModel: viewModel,
          showsDepartureEdgePeeks: selectedDetent == .large,
          onSelectPlace: onSelectPlace,
          onDirections: onDirections
        )
        // Keep nested horizontal carousels usable while the sheet's vertical scroll is locked.
        .environment(\.isScrollEnabled, true)
        // Resolve content colors consistently as the sheet transitions from glass to opaque.
        .environment(\.backgroundMaterial, nil)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .contentWidth()
        // Another place starts afresh. Not around the scroll view: with buttons in the bar, the
        // sheet would then stop telling its height, and never let its content scroll.
        .id(place.id)
      }
      .scrollPosition($scrollPosition)
      .scrollDisabled(selectedDetent != .large)
      .scrollEdgeEffectStyle(.soft, for: .top)
      .scrollEdgeEffectHidden(selectedDetent != .large || !hasScrolledDetails, for: .top)
      .scrollEdgeEffectStyle(.soft, for: .bottom)
      .onScrollGeometryChange(for: Bool.self) { geometry in
        geometry.contentOffset.y + geometry.contentInsets.top > 1
      } action: { _, isScrolled in
        hasScrolledDetails = isScrolled
      }
      // Let the system manage the lower edge as the sheet and its safe area resize.
      .safeAreaBar(edge: .bottom, spacing: 0) {
        Color.clear.frame(height: 12).allowsHitTesting(false)
      }
      .navigationTitle(place.displayName)
      .navigationSubtitle(subtitle)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close, action: onClose)
        }
        ToolbarItem(placement: .topBarTrailing) { pinButton }
      }
    }
    .onChange(of: place.id) { _, _ in
      scrollPosition.scrollTo(edge: .top)
      hasScrolledDetails = false
    }
    .sensoryFeedback(trigger: PinState(placeID: place.id, isPinned: isPinned)) { old, new in
      // Not for moving on to another place.
      old.placeID == new.placeID ? .selection : nil
    }
    .presentationDetents([.fraction(Self.cardFraction), .large], selection: $selectedDetent)
    .presentationBackgroundInteraction(.enabled(upThrough: .fraction(Self.cardFraction)))
    .presentationDragIndicator(.visible)
    // On a wide screen the sheet stands on the leading side, beside the map, not across it.
    .leadingPresentationPlacement()
  }

  /// What the place is, and the floor it is on.
  private var subtitle: String {
    [place.subtitle, place.displayFloor].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
  }

  /// Filled while the place is pinned.
  @ViewBuilder
  private var pinButton: some View {
    let button = Button(
      isPinned ? String(localized: "Unpin", bundle: .module) : String(localized: "Pin", bundle: .module),
      systemImage: isPinned ? "pin.fill" : "pin"
    ) {
      withAnimation(.snappy) { viewModel.togglePin(place) }
    }
    if isPinned {
      button
        .buttonStyle(.glassProminent)
        .tint(.indigo)
    } else {
      button
    }
  }

  private var isPinned: Bool { viewModel.isPinned(place) }

  private struct PinState: Equatable {
    let placeID: String
    let isPinned: Bool
  }
}

extension EnvironmentValues {
  /// Set while a review has something in it that closing the sheets would lose.
  @Entry var isDraftingReview: Binding<Bool> = .constant(false)
}

private extension View {
  /// Directions open at the height of a place's card, so the map behind has the same room.
  func campusSheet() -> some View {
    presentationDetents([.fraction(CampusPlaceSheet.cardFraction), .large])
      .presentationBackgroundInteraction(.enabled(upThrough: .fraction(CampusPlaceSheet.cardFraction)))
      .presentationDragIndicator(.visible)
      .leadingPresentationPlacement()
  }
}
