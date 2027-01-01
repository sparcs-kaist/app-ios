//
//  CampusMapLibreView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import UIKit
import os
import BuddyDomain
@preconcurrency import MapLibre

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// MapLibre's map with campus on it: the base map in the chosen style, and above it the shuttle's
/// road and buses, the user's location and a marker for each place.
struct CampusMapLibreView: UIViewRepresentable {
  let tiles: CampusMapTiles
  let style: CampusMapStyle
  let isDark: Bool
  let camera: CampusMapCamera
  /// What the bars, the chips and the sheet cover.
  let insets: UIEdgeInsets
  let places: [CampusPlace]
  /// Buildings and sculptures to show in 3D.
  var landmarks: [CampusLandmark] = []
  let selectedPlaceID: String?
  /// Shows every place at any zoom, even where markers overlap, rather than the ones that fit.
  let showsAllPlaces: Bool
  /// The user's lectures to name under each place, by its ID.
  var lectures: [String: [CampusMapLecture]] = [:]
  /// Nil to leave the user off the map.
  let currentLocation: CLLocationCoordinate2D?
  /// Empty while the shuttle isn't in focus.
  let route: [CLLocationCoordinate2D]
  /// The way the user asked for, from start to end; empty when none.
  let directions: [CampusDirectionsLine]
  /// Where the buses are at a moment.
  let buses: (Date) -> [CLLocationCoordinate2D]
  /// Whether the map can be moved and its places tapped.
  var isInteractive = true
  /// The tapped place, or nil for a tap on the map itself.
  let onSelect: (String?) -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(self)
  }

  func makeUIView(context: Context) -> MLNMapView {
    // Given a style from the start; without one, MapLibre downloads its own demo map first.
    let map = MapView(frame: .zero, styleURL: context.coordinator.nextStyleURL())
    map.onLayout = { [weak map, weak coordinator = context.coordinator] in
      guard let map else { return }
      coordinator?.followCamera(on: map)
    }
    map.delegate = context.coordinator
    map.automaticallyAdjustsContentInset = false
    map.logoView.isHidden = true
    // Far enough out for a phone to show the main and Munji campuses together.
    map.minimumZoomLevel = 12
    map.maximumZoomLevel = 20
    map.maximumPitch = 60
    map.compassViewPosition = .topRight
    map.attributionButtonPosition = .bottomLeft
    map.tintColor = .secondaryLabel
    map.setCenter(CampusMapCamera.mainCampus, zoomLevel: 14.3, animated: false)

    guard isInteractive else {
      map.isScrollEnabled = false
      map.isZoomEnabled = false
      map.isRotateEnabled = false
      map.isPitchEnabled = false
      return map
    }

    // Single taps pick places, once MapLibre's double tap to zoom has let them go.
    let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.didTap(_:)))
    for case let recognizer as UITapGestureRecognizer in map.gestureRecognizers ?? [] where recognizer.numberOfTapsRequired == 2 {
      tap.require(toFail: recognizer)
    }
    map.addGestureRecognizer(tap)
    return map
  }

  func updateUIView(_ map: MLNMapView, context: Context) {
    context.coordinator.update(to: self, on: map)
  }

  static func dismantleUIView(_ map: MLNMapView, coordinator: Coordinator) {
    coordinator.stop()
  }

  /// Tells when it has a size, which can be after its style has loaded.
  private final class MapView: MLNMapView {
    var onLayout: (() -> Void)?

    override func layoutSubviews() {
      super.layoutSubviews()
      onLayout?()
    }
  }

  @MainActor
  final class Coordinator: NSObject, @preconcurrency MLNMapViewDelegate {
    private enum ID {
      static let places = "buddy-places"
      static let placeDots = "buddy-place-dots"
      static let selectedPlace = "buddy-selected-place"
      static let location = "buddy-location"
      static let locationHalo = "buddy-location-halo"
      static let route = "buddy-route"
      static let routeCasing = "buddy-route-casing"
      static let buses = "buddy-buses"
      static let directions = "buddy-directions"
      static let landmarks = "buddy-landmarks"
    }

    /// From here on every place has its marker, whatever its priority. A whole number, because
    /// MapLibre lays symbols out once per zoom level.
    private static let everyPlaceZoom = 17
    /// From here on a place without room for its marker is a dot. Further out they'd be confetti.
    private static let dotZoom: Float = 15

    private struct StyleRequest: Equatable {
      let style: CampusMapStyle
      let isDark: Bool
      let tiles: CampusMapTiles
    }

    private var content: CampusMapLibreView
    private var styleRequest: StyleRequest?
    private var bounds: CampusMapTiles.Bounds?
    private var camera: CampusMapCamera?
    private var busUpdates: Task<Void, Never>?
    private var landmarkLoading: Task<Void, Never>?
    /// Kept from style to style, by file.
    private var landmarkModels: [URL: CampusLandmarkModel] = [:]
    private var landmarkTextures: [URL: any MTLTexture] = [:]
    private weak var landmarkLayer: CampusLandmarkLayer?
    private var plainBuildings = CampusPlainBuildings()
    private var lastBuildingUpdate: TimeInterval = 0

    init(_ content: CampusMapLibreView) {
      self.content = content
    }

    func stop() {
      busUpdates?.cancel()
      landmarkLoading?.cancel()
    }

    // MARK: - Updates

    func update(to content: CampusMapLibreView, on map: MLNMapView) {
      let previous = self.content
      self.content = content

      layOutOrnaments(on: map)
      if bounds != content.tiles.bounds {
        bounds = content.tiles.bounds
        map.maximumScreenBounds = Self.screenBounds(around: content.tiles.bounds)
      }
      if let url = nextStyleURL() { map.styleURL = url }

      // A style that is still loading gets everything in `didFinishLoading`.
      if let style = map.style, style.source(withIdentifier: ID.places) != nil {
        if previous.places != content.places || previous.lectures != content.lectures { showPlaces(in: style) }
        if previous.selectedPlaceID != content.selectedPlaceID || previous.showsAllPlaces != content.showsAllPlaces {
          showSelection(in: style)
        }
        if previous.currentLocation?.latitude != content.currentLocation?.latitude
          || previous.currentLocation?.longitude != content.currentLocation?.longitude {
          showLocation(in: style)
        }
        if !previous.route.elementsEqual(content.route, by: { $0.latitude == $1.latitude && $0.longitude == $1.longitude }) {
          showRoute(in: style)
        }
        if previous.directions != content.directions { showDirections(in: style) }
        if previous.landmarks != content.landmarks { showLandmarks(on: map) }
      }

      followCamera(on: map)
    }

    func followCamera(on map: MLNMapView) {
      // Nothing fits a view without a size; it is asked again once it has one.
      guard camera != content.camera, !map.bounds.isEmpty else { return }
      // The first one opens on campus; there is nowhere to travel from.
      let isFirst = camera == nil
      // Noted first, as moving can lay the map out again.
      camera = content.camera
      move(map, to: content.camera.target, animated: !isFirst)
    }

    /// The file of the style to show, or nil while it is the one already showing.
    func nextStyleURL() -> URL? {
      let next = StyleRequest(style: content.style, isDark: content.isDark, tiles: content.tiles)
      guard next != styleRequest else { return nil }
      do {
        let url = try next.style.fileURL(isDark: next.isDark, tiles: next.tiles)
        styleRequest = next
        return url
      } catch {
        logger.error("Map style unavailable: \(error.localizedDescription, privacy: .public)")
        return nil
      }
    }

    private func layOutOrnaments(on map: MLNMapView) {
      // MapLibre starts from the view's own safe area, which knows the bars but not the chips,
      // the cards or the sheet.
      let top = max(content.insets.top - map.safeAreaInsets.top, 0) + 8
      let bottom = max(content.insets.bottom - map.safeAreaInsets.bottom, 0) + 4
      let leading = max(content.insets.left - map.safeAreaInsets.left, 0) + 12
      map.compassViewMargins = CGPoint(x: 12, y: top)
      map.attributionButtonMargins = CGPoint(x: leading, y: bottom)
    }

    private func move(_ map: MLNMapView, to target: CampusMapCamera.Target, animated: Bool) {
      let camera: MLNMapCamera
      var insets = content.insets
      switch target {
      case .campus:
        camera = fitting(Self.mainCampus, insets: insets, on: map)
      case .fitting(let coordinates):
        // Room for the lectures listed under the lowest marker.
        if !content.lectures.isEmpty { insets.bottom += 48 }
        let latitudes = coordinates.map(\.latitude), longitudes = coordinates.map(\.longitude)
        camera = fitting(
          MLNCoordinateBounds(
            sw: CLLocationCoordinate2D(latitude: latitudes.min() ?? 0, longitude: longitudes.min() ?? 0),
            ne: CLLocationCoordinate2D(latitude: latitudes.max() ?? 0, longitude: longitudes.max() ?? 0)
          ),
          insets: insets,
          margin: 36,
          on: map
        )
      case .point(let coordinate, let zoom):
        camera = MLNMapCamera(
          lookingAtCenter: coordinate,
          // Never back out from a closer look, which would take markers away.
          altitude: MLNAltitudeForZoomLevel(max(zoom, map.zoomLevel), 0, coordinate.latitude, map.bounds.size),
          pitch: 0,
          heading: 0
        )
      }
      // The insets again: a camera that fits something is only zoomed for them, not moved.
      map.setCamera(
        camera,
        withDuration: animated ? 0.6 : 0,
        animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut),
        edgePadding: insets
      )
    }

    /// How far the edges of the screen may go: half the map past each of its own edges. Munji
    /// campus is right by the northern one, and would otherwise stay under the bars.
    private static func screenBounds(around bounds: CampusMapTiles.Bounds) -> MLNCoordinateBounds {
      let latitudeMargin = (bounds.north - bounds.south) / 2
      let longitudeMargin = (bounds.east - bounds.west) / 2
      return MLNCoordinateBounds(
        sw: CLLocationCoordinate2D(latitude: bounds.south - latitudeMargin, longitude: bounds.west - longitudeMargin),
        ne: CLLocationCoordinate2D(latitude: bounds.north + latitudeMargin, longitude: bounds.east + longitudeMargin)
      )
    }

    private static let mainCampus = MLNCoordinateBounds(
      sw: CLLocationCoordinate2D(latitude: 36.3648, longitude: 127.3558),
      ne: CLLocationCoordinate2D(latitude: 36.3758, longitude: 127.3678)
    )

    private func fitting(
      _ bounds: MLNCoordinateBounds,
      insets: UIEdgeInsets,
      margin: CGFloat = 0,
      on map: MLNMapView
    ) -> MLNMapCamera {
      let level = MLNMapCamera(lookingAtCenter: map.centerCoordinate, altitude: map.camera.altitude, pitch: 0, heading: 0)
      var padding = insets
      padding.top += margin
      padding.bottom += margin
      padding.left += margin
      padding.right += margin
      return map.camera(level, fitting: bounds, edgePadding: padding)
    }

    // MARK: - Layers

    private var theme: CampusMapTheme? {
      content.style.theme(isDark: content.isDark)
    }

    /// A style starts without any of this, so it is added again each time one loads.
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
      for category in CampusPlaceCategory.allCases {
        style.setImage(PlaceMarkerImage.disc(for: category, isDark: content.isDark, theme: theme), forName: PlaceMarkerImage.name(for: category))
        style.setImage(PlaceMarkerImage.balloon(for: category, isDark: content.isDark, theme: theme), forName: PlaceMarkerImage.name(for: category, isSelected: true))
      }
      addLandmarkLayer(to: style)
      addRouteLayers(to: style)
      addDirectionsLayers(to: style)
      addPlaceLayers(to: style)
      addLocationLayers(to: style)
      showPlaces(in: style)
      showSelection(in: style)
      showLocation(in: style)
      showRoute(in: style)
      showDirections(in: style)
      showLandmarks(on: mapView)
      followCamera(on: mapView)
    }

    func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: any Error) {
      logger.error("Map failed to load: \(error.localizedDescription, privacy: .public)")
    }

    /// Over the style's own 3D buildings and under every name. A style that draws buildings flat
    /// keeps the landmarks flat too.
    private func addLandmarkLayer(to style: MLNStyle) {
      guard let buildings = style.layers.last(where: { $0 is MLNFillExtrusionStyleLayer }) else { return }
      let layer = CampusLandmarkLayer(
        identifier: ID.landmarks,
        tint: .init(style: content.style, isDark: content.isDark),
        minimumZoom: Double(buildings.minimumZoomLevel)
      )
      style.insertLayer(layer, above: buildings)
      landmarkLayer = layer
      plainBuildings = CampusPlainBuildings()
    }

    func mapViewRegionIsChanging(_ mapView: MLNMapView) {
      // The tiles reach past the screen, so what comes into view between two looks is mostly there.
      guard CACurrentMediaTime() - lastBuildingUpdate > 0.2 else { return }
      showPlainBuildings(on: mapView)
    }

    func mapViewDidBecomeIdle(_ mapView: MLNMapView) {
      showPlainBuildings(on: mapView)
    }

    /// Tells the landmarks which plain buildings could be in front of them.
    private func showPlainBuildings(on map: MLNMapView) {
      guard let layer = landmarkLayer, !layer.models.isEmpty, let style = map.style, let device = map.backendResource().device,
            let buildings = style.layers.last(where: { $0 is MLNFillExtrusionStyleLayer }) as? MLNFillExtrusionStyleLayer,
            map.zoomLevel > Double(buildings.minimumZoomLevel), let tileLayer = buildings.sourceLayerIdentifier,
            let source = buildings.sourceIdentifier.flatMap(style.source) as? MLNVectorTileSource else { return }
      lastBuildingUpdate = CACurrentMediaTime()
      let features = source.features(sourceLayerIdentifiers: [tileLayer], predicate: nil)
      // Only for a change: a repaint ends in the map being idle again.
      guard let mesh = plainBuildings.mesh(of: features, around: layer.models, device: device) else { return }
      layer.plainBuildings = mesh
      map.triggerRepaint()
    }

    /// Draws the landmarks once what was asked for before is read: they mostly share their files.
    private func showLandmarks(on map: MLNMapView) {
      let previous = landmarkLoading
      landmarkLoading = Task { [weak self, weak map] in
        await previous?.value
        guard !Task.isCancelled, let map else { return }
        await self?.loadLandmarks(on: map)
      }
    }

    /// Reads what isn't in memory yet, away from the main thread: the models, then all that makes them look better.
    private func loadLandmarks(on map: MLNMapView) async {
      guard let layer = landmarkLayer, let device = map.backendResource().device else { return }
      let landmarks = content.landmarks
      let isNight = layer.isNight

      func draw() {
        layer.materials = (landmarks.first { !$0.materials.isEmpty }?.materials ?? [:]).compactMapValues { landmarkTextures[$0] }
        let drawn = layer.models
        layer.models = landmarks.compactMap { landmark in
          // One that is being replaced stays until the new one is read.
          guard let model = landmarkModels[landmark.modelURL] else { return drawn.first { $0.landmark.id == landmark.id } }
          let light = landmark.light
          return CampusLandmarkLayer.Model(
            landmark: landmark, model: model,
            light: (isNight ? light?.night : light?.day).flatMap { landmarkTextures[$0] },
            windows: light?.windows.flatMap { landmarkTextures[$0] },
            floors: light?.floors.flatMap { landmarkTextures[$0.url] }
          )
        }
        map.triggerRepaint()
      }

      // Each shows as soon as it is read. One at a time: a model already takes every core.
      for landmark in landmarks where landmarkModels[landmark.modelURL] == nil {
        landmarkModels[landmark.modelURL] = await Task.detached {
          await CampusLandmarkModel(contentsOf: landmark.modelURL, id: landmark.id, device: device)
        }.value
        guard !Task.isCancelled else { return }
        draw()
      }
      let current = Set(landmarks.map(\.modelURL))
      landmarkModels = landmarkModels.filter { current.contains($0.key) }
      draw()
      guard !Task.isCancelled else { return }

      let files = landmarks.flatMap { CampusLandmarkTexture.all(of: $0, isNight: isNight) }
      let textures = Dictionary(files.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
      // Before the new ones: day and night together would take twice the memory.
      landmarkTextures = landmarkTextures.filter { textures[$0.key] != nil }
      let unread = textures.filter { landmarkTextures[$0.key] == nil }
      guard !unread.isEmpty else { return }
      let read = await Task.detached {
        await withTaskGroup(of: (URL, CampusLandmarkTexture.Loaded?).self) { group in
          for (url, texture) in unread {
            group.addTask { (url, await texture.load(device: device)) }
          }
          return await group.reduce(into: [URL: CampusLandmarkTexture.Loaded]()) { $0[$1.0] = $1.1 }
        }
      }.value
      landmarkTextures.merge(read.mapValues(\.texture)) { _, new in new }
      draw()
    }

    /// The outline around names.
    private var labelHalo: UIColor {
      theme?.casing ?? (content.isDark ? UIColor(red: 0.11, green: 0.13, blue: 0.17, alpha: 0.95) : .white)
    }

    /// A place's name, and under it a line for each lecture there: a dot in its timetable colour,
    /// then its name in the same colour, made readable.
    private func labelText(_ name: String) -> NSExpression {
      var format: [Any] = ["format", ["get", name], [String: Any]()]
      for index in 0..<(content.lectures.values.map(\.count).max() ?? 0) {
        format += [
          ["get", "lectureDot\(index)"],
          ["font-scale": 1, "text-color": ["to-color", ["get", "lectureColor\(index)"]]] as [String: Any],
          ["get", "lecture\(index)"],
          ["font-scale": 0.85, "text-color": ["to-color", ["get", "lectureTextColor\(index)"]]] as [String: Any]
        ] as [Any]
      }
      return NSExpression(mglJSONObject: format)
    }

    /// What `labelText` reads for one place. Every place has a value for every line, if an empty one.
    private func lectureAttributes(of place: CampusPlace) -> [String: Any] {
      let lectures = content.lectures[place.id] ?? []
      var attributes: [String: Any] = [:]
      for index in 0..<(content.lectures.values.map(\.count).max() ?? 0) {
        let lecture = lectures.indices.contains(index) ? lectures[index] : nil
        attributes["lectureDot\(index)"] = lecture == nil ? "" : "\n•"
        // A space that keeps the dot on the name's first line.
        attributes["lecture\(index)"] = lecture.map { "\u{00A0}" + $0.name.drawableOnMap } ?? ""
        attributes["lectureColor\(index)"] = (lecture?.color ?? .black).cssColor
        attributes["lectureTextColor\(index)"] = (lecture?.color ?? .black).readable(on: labelHalo).cssColor
      }
      return attributes
    }

    private func addPlaceLayers(to style: MLNStyle) {
      let source = MLNShapeSource(identifier: ID.places, shape: nil)
      style.addSource(source)

      let halo = labelHalo

      // Under the markers, so it shows only the places whose marker found no room.
      let dots = MLNCircleStyleLayer(identifier: ID.placeDots, source: source)
      dots.minimumZoomLevel = Self.dotZoom
      dots.circleRadius = NSExpression(forConstantValue: 2.5)
      dots.circleColor = theme?.label.map { NSExpression(forConstantValue: $0) }
        ?? NSExpression(mglJSONObject: ["to-color", ["get", "color"]])
      dots.circleStrokeColor = NSExpression(forConstantValue: halo)
      dots.circleStrokeWidth = NSExpression(forConstantValue: 0.75)
      style.addLayer(dots)

      func layer(_ identifier: String) -> MLNSymbolStyleLayer {
        let layer = MLNSymbolStyleLayer(identifier: identifier, source: source)
        layer.textFontNames = NSExpression(forConstantValue: [content.style.labelFontName])
        layer.textColor = theme?.label.map { NSExpression(forConstantValue: $0) }
          ?? NSExpression(mglJSONObject: ["to-color", ["get", content.isDark ? "darkLabelColor" : "labelColor"]])
        layer.textHaloColor = NSExpression(forConstantValue: halo)
        layer.textHaloWidth = NSExpression(forConstantValue: 1.3)
        layer.maximumTextWidth = NSExpression(forConstantValue: 8)
        return layer
      }

      let places = layer(ID.places)
      places.iconImageName = NSExpression(forKeyPath: "icon")
      places.textFontSize = NSExpression(forConstantValue: 12)
      places.textRadialOffset = NSExpression(forConstantValue: 1.05)
      places.textJustification = NSExpression(forConstantValue: "auto")
      // A marker stays where its name doesn't fit.
      places.textOptional = NSExpression(forConstantValue: true)
      places.symbolSortKey = NSExpression(forKeyPath: "priority")
      style.addLayer(places)

      let selected = layer(ID.selectedPlace)
      selected.iconImageName = NSExpression(forKeyPath: "selectedIcon")
      selected.textAnchor = NSExpression(forConstantValue: "top")
      // Plain black or white, which sets it apart from the names around it.
      selected.textColor = NSExpression(forConstantValue: content.isDark ? UIColor.white : UIColor(white: 0.12, alpha: 1))
      selected.textHaloColor = NSExpression(forConstantValue: content.isDark ? UIColor.black : UIColor.white)
      selected.iconAnchor = NSExpression(forConstantValue: "bottom")
      selected.iconOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: PlaceMarkerImage.balloonBottomMargin)))
      selected.iconAllowsOverlap = NSExpression(forConstantValue: true)
      selected.iconIgnoresPlacement = NSExpression(forConstantValue: true)
      selected.textAllowsOverlap = NSExpression(forConstantValue: true)
      selected.textFontSize = NSExpression(forConstantValue: 13)
      selected.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 0.55)))
      style.addLayer(selected)
    }

    private func showPlaces(in style: MLNStyle) {
      addNumberedMarkers(to: style)
      // Beside the marker where there is room, else under or over it; with lectures to list, under
      // it first.
      let places = style.layer(withIdentifier: ID.places) as? MLNSymbolStyleLayer
      places?.textVariableAnchor = NSExpression(
        forConstantValue: content.lectures.isEmpty ? ["left", "right", "top", "bottom"] : ["top", "left", "right", "bottom"]
      )
      places?.text = labelText("label")
      (style.layer(withIdentifier: ID.selectedPlace) as? MLNSymbolStyleLayer)?.text = labelText("name")
      let features = content.places.map { place in
        let palette = theme?.palette(place.category) ?? place.category.palette
        let feature = MLNPointFeature()
        feature.coordinate = place.coordinate
        feature.attributes = [
          "id": place.id,
          "name": place.displayNameWithCode.drawableOnMap,
          // The P says it all; dozens of car parks share one name.
          "label": place.category == .parking ? "" : place.displayNameWithCode.drawableOnMap,
          "color": palette.marker.cssColor,
          "labelColor": palette.label.cssColor,
          "darkLabelColor": palette.darkLabel.cssColor,
          "icon": PlaceMarkerImage.name(for: place.category, text: place.iconText),
          "selectedIcon": PlaceMarkerImage.name(for: place.category, text: place.iconText, isSelected: true),
          "priority": place.priority
        ].merging(lectureAttributes(of: place)) { value, _ in value }
        return feature
      }
      (style.source(withIdentifier: ID.places) as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: features)
    }

    /// Shuttle stops have markers of their own, known only once the places are.
    private func addNumberedMarkers(to style: MLNStyle) {
      for place in content.places {
        guard let text = place.iconText else { continue }
        let name = PlaceMarkerImage.name(for: place.category, text: text)
        guard style.image(forName: name) == nil else { continue }
        style.setImage(PlaceMarkerImage.disc(for: place.category, text: text, isDark: content.isDark, theme: theme), forName: name)
        style.setImage(
          PlaceMarkerImage.balloon(for: place.category, text: text, isDark: content.isDark, theme: theme),
          forName: PlaceMarkerImage.name(for: place.category, text: text, isSelected: true)
        )
      }
    }

    private func showSelection(in style: MLNStyle) {
      let id = content.selectedPlaceID ?? ""
      if let places = style.layer(withIdentifier: ID.places) as? MLNSymbolStyleLayer {
        places.predicate = NSPredicate(format: "id != %@", id)
        // Zoomed out, the more important places win the room there is. Close up nothing is left
        // out, not even the restaurants a few metres apart in one building.
        places.iconAllowsOverlap = content.showsAllPlaces
          ? NSExpression(forConstantValue: true)
          : NSExpression(mglJSONObject: ["step", ["zoom"], false, Self.everyPlaceZoom, true])
      }
      (style.layer(withIdentifier: ID.placeDots) as? MLNCircleStyleLayer)?.predicate = NSPredicate(format: "id != %@", id)
      (style.layer(withIdentifier: ID.selectedPlace) as? MLNSymbolStyleLayer)?.predicate = NSPredicate(format: "id == %@", id)
    }

    /// The blue dot, drawn by hand because the mock location isn't the device's.
    private func addLocationLayers(to style: MLNStyle) {
      let source = MLNShapeSource(identifier: ID.location, shape: nil)
      style.addSource(source)

      let halo = MLNCircleStyleLayer(identifier: ID.locationHalo, source: source)
      halo.circleRadius = NSExpression(forConstantValue: 22)
      halo.circleColor = NSExpression(forConstantValue: (theme?.location ?? .systemBlue).withAlphaComponent(0.18))
      style.addLayer(halo)

      let dot = MLNCircleStyleLayer(identifier: ID.location, source: source)
      dot.circleRadius = NSExpression(forConstantValue: 7)
      dot.circleColor = NSExpression(forConstantValue: theme?.location ?? .systemBlue)
      dot.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
      dot.circleStrokeWidth = NSExpression(forConstantValue: 3)
      style.addLayer(dot)
    }

    private func showLocation(in style: MLNStyle) {
      let point = content.currentLocation.map { coordinate in
        let point = MLNPointFeature()
        point.coordinate = coordinate
        return point
      }
      (style.source(withIdentifier: ID.location) as? MLNShapeSource)?.shape = point
    }

    private func addRouteLayers(to style: MLNStyle) {
      let source = MLNShapeSource(identifier: ID.route, shape: nil)
      style.addSource(source)
      // A casing under the line, as Apple Maps draws transit lines, so it holds up over roads.
      for (identifier, color, width) in [(ID.routeCasing, theme?.rideCasing ?? theme?.casing ?? .white, 8), (ID.route, theme?.shuttle ?? .systemBlue, 5)] {
        let line = MLNLineStyleLayer(identifier: identifier, source: source)
        line.lineColor = NSExpression(forConstantValue: color)
        line.lineWidth = NSExpression(forConstantValue: width)
        line.lineCap = NSExpression(forConstantValue: "round")
        line.lineJoin = NSExpression(forConstantValue: "round")
        style.addLayer(line)
      }

      let buses = MLNShapeSource(identifier: ID.buses, shape: nil)
      style.addSource(buses)
      let layer = MLNSymbolStyleLayer(identifier: ID.buses, source: buses)
      layer.iconImageName = NSExpression(forConstantValue: PlaceMarkerImage.name(for: .olevStop))
      layer.iconAllowsOverlap = NSExpression(forConstantValue: true)
      layer.iconIgnoresPlacement = NSExpression(forConstantValue: true)
      style.addLayer(layer)
    }

    private func showRoute(in style: MLNStyle) {
      var coordinates = content.route
      (style.source(withIdentifier: ID.route) as? MLNShapeSource)?.shape = coordinates.isEmpty
        ? nil
        : MLNPolylineFeature(coordinates: &coordinates, count: UInt(coordinates.count))

      busUpdates?.cancel()
      guard let buses = style.source(withIdentifier: ID.buses) as? MLNShapeSource else { return }
      guard !coordinates.isEmpty else {
        buses.shape = nil
        return
      }
      busUpdates = Task { [weak self, weak buses] in
        while !Task.isCancelled, let self, let buses {
          buses.shape = MLNShapeCollectionFeature(shapes: self.content.buses(.now).map { coordinate in
            let bus = MLNPointFeature()
            bus.coordinate = coordinate
            return bus
          })
          try? await Task.sleep(for: .seconds(1))
        }
      }
    }

    /// Dots for the parts on foot, as Apple Maps draws them, and a line for the ride.
    private func addDirectionsLayers(to style: MLNStyle) {
      let source = MLNShapeSource(identifier: ID.directions, shape: nil)
      style.addSource(source)

      func addLine(_ name: String, _ kind: String, color: UIColor, width: Double) {
        let line = MLNLineStyleLayer(identifier: "\(ID.directions)-\(name)", source: source)
        line.predicate = NSPredicate(format: "kind == %@", kind)
        line.lineColor = NSExpression(forConstantValue: color)
        line.lineWidth = NSExpression(forConstantValue: width)
        line.lineCap = NSExpression(forConstantValue: "round")
        line.lineJoin = NSExpression(forConstantValue: "round")
        style.addLayer(line)
      }
      // Images along the line: MapLibre stretches a line's own dashes between zoom levels.
      func addDots(_ kind: String, color: UIColor, size: CGFloat, edge: UIColor? = nil, inBlocks: Bool = false) {
        let name = "\(ID.directions)-\(kind)"
        let circle = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { context in
          let bounds = CGRect(x: 0, y: 0, width: size, height: size)
          let edgeWidth: CGFloat = edge == nil ? 0 : inBlocks ? 1.5 : 1
          for (color, rect) in [(edge ?? color, bounds), (color, bounds.insetBy(dx: edgeWidth, dy: edgeWidth))] {
            color.setFill()
            if inBlocks {
              context.fill(rect)
            } else {
              context.cgContext.fillEllipse(in: rect)
            }
          }
        }
        style.setImage(circle, forName: name)
        let dots = MLNSymbolStyleLayer(identifier: name, source: source)
        dots.predicate = NSPredicate(format: "kind == %@", kind)
        dots.symbolPlacement = NSExpression(forConstantValue: "line")
        dots.symbolSpacing = NSExpression(forConstantValue: inBlocks ? 14 : 9)
        dots.iconImageName = NSExpression(forConstantValue: name)
        dots.iconPadding = NSExpression(forConstantValue: 0)
        dots.iconAllowsOverlap = NSExpression(forConstantValue: true)
        dots.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        style.addLayer(dots)
      }

      typealias Kind = CampusDirectionsLine.Kind
      addLine("ride-casing", Kind.ride.rawValue, color: theme?.rideCasing ?? theme?.casing ?? .white, width: 9)
      addLine("ride-line", Kind.ride.rawValue, color: theme?.directions ?? .systemBlue, width: 6)
      let walksInBlocks = theme?.walksInBlocks ?? false
      addDots(
        Kind.walk.rawValue,
        color: theme?.directions ?? .systemBlue,
        size: walksInBlocks ? 9 : theme?.walkEdge == nil ? 6 : 8,
        edge: theme?.walkEdge,
        inBlocks: walksInBlocks
      )
      addDots(Kind.approach.rawValue, color: .systemGray, size: 5)

      let ends = MLNCircleStyleLayer(identifier: "\(ID.directions)-ends", source: source)
      ends.predicate = NSPredicate(format: "kind == %@", "end")
      ends.circleRadius = NSExpression(forConstantValue: 5)
      ends.circleColor = NSExpression(forConstantValue: UIColor.white)
      ends.circleStrokeColor = NSExpression(forConstantValue: theme?.directions ?? .systemBlue)
      ends.circleStrokeWidth = NSExpression(forConstantValue: 3)
      style.addLayer(ends)
    }

    private func showDirections(in style: MLNStyle) {
      guard let source = style.source(withIdentifier: ID.directions) as? MLNShapeSource else { return }
      let lines = content.directions.map { line in
        var coordinates = line.points.map(\.coordinate)
        let feature = MLNPolylineFeature(coordinates: &coordinates, count: UInt(coordinates.count))
        feature.attributes = ["kind": line.kind.rawValue]
        return feature
      }
      // Where it starts and ends, and where the user gets on and off.
      let rides = content.directions.filter { $0.kind == .ride }.flatMap { [$0.points.first, $0.points.last] }
      let ends = ([content.directions.first?.points.first, content.directions.last?.points.last] + rides).compactMap { point in
        point.map { point in
          let end = MLNPointFeature()
          end.coordinate = point.coordinate
          end.attributes = ["kind": "end"]
          return end
        }
      }
      source.shape = MLNShapeCollectionFeature(shapes: lines + ends)
    }

    // MARK: - Taps

    /// Picks the place nearest the tap, within a finger's width.
    @objc func didTap(_ tap: UITapGestureRecognizer) {
      guard tap.state == .ended, let map = tap.view as? MLNMapView else { return }
      let point = tap.location(in: map)
      let area = CGRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44)
      let nearest = map.visibleFeatures(in: area, styleLayerIdentifiers: [ID.places, ID.placeDots, ID.selectedPlace])
        .min { distance(from: point, to: $0, on: map) < distance(from: point, to: $1, on: map) }
      content.onSelect(nearest?.attribute(forKey: "id") as? String)
    }

    private func distance(from point: CGPoint, to feature: any MLNFeature, on map: MLNMapView) -> CGFloat {
      let position = map.convert(feature.coordinate, toPointTo: map)
      return hypot(position.x - point.x, position.y - point.y)
    }
  }
}

/// A lecture to name on the map.
struct CampusMapLecture: Equatable {
  let name: String
  /// Its colour in the timetable.
  let color: UIColor
}

private extension UIColor {
  /// The same hue, darker or lighter until it can be read over `background`. Timetable colours are
  /// made to sit behind text, and many are too pale or too dark to be it.
  func readable(on background: UIColor) -> UIColor {
    let isLight = background.luminance > 0.18
    let end: UIColor = isLight ? .black : .white
    // Dark maps are not as dark as the outline, so the text has to stand out by more.
    let contrast = isLight ? 4.5 : 8
    return stride(from: 0.0, through: 1, by: 0.05).lazy
      .map { self.mixed(with: end, by: $0) }
      .first { $0.contrast(with: background) >= contrast } ?? end
  }

  private func mixed(with other: UIColor, by fraction: Double) -> UIColor {
    let from = components, to = other.components
    let mixed = zip(from, to).map { $0 + ($1 - $0) * fraction }
    return UIColor(red: mixed[0], green: mixed[1], blue: mixed[2], alpha: 1)
  }

  /// As WCAG defines it, from 1 to 21.
  private func contrast(with other: UIColor) -> Double {
    let pair = [luminance, other.luminance]
    return (pair.max()! + 0.05) / (pair.min()! + 0.05)
  }

  private var luminance: Double {
    let linear = components.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }

  private var components: [Double] {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
    getRed(&red, green: &green, blue: &blue, alpha: nil)
    return [red, green, blue].map { min(max(Double($0), 0), 1) }
  }

  /// As a style expression reads a colour.
  var cssColor: String {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
    getRed(&red, green: &green, blue: &blue, alpha: nil)
    return "rgb(\(Int((red * 255).rounded())), \(Int((green * 255).rounded())), \(Int((blue * 255).rounded())))"
  }
}

private extension String {
  /// Without the characters the map has no glyphs for: one of them would keep every name near it
  /// from being drawn. Latin letters and punctuation are bundled with the styles, and Hangul,
  /// kana and Chinese characters come from the system font.
  var drawableOnMap: String {
    String(String.UnicodeScalarView(unicodeScalars.filter { scalar in
      switch scalar.value {
      case ..<0x200, 0x2000..<0x2100, 0x3000..<0xA000, 0xAC00..<0xD7A4: true
      default: false
      }
    }))
  }
}
