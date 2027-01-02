//
//  CampusMapStylePreview.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import CoreLocation
import SwiftUI
import UIKit
import BuddyDomain
@preconcurrency import MapLibre

/// A piece of campus drawn in a style: the real map, from the same tiles, as a still picture. The
/// left half is the style in light mode and the right half in dark, whichever the app is in.
struct CampusMapStylePreview: View {
  let style: CampusMapStyle
  /// Nil while the tiles are on their way.
  let tiles: CampusMapTiles?

  @State private var images: Images?

  private struct Images {
    let light: UIImage
    let dark: UIImage
  }

  var body: some View {
    Rectangle()
      .fill(.fill.tertiary)
      .aspectRatio(CampusMapSnapshot.size.width / CampusMapSnapshot.size.height, contentMode: .fit)
      .overlay {
        if let images {
          ZStack {
            picture(images.light)
            picture(images.dark)
              .mask {
                HStack(spacing: 0) {
                  Color.clear
                  Color.black
                }
              }
          }
          .transition(.opacity)
        } else {
          Image(systemName: "map")
            .font(.title2)
            .foregroundStyle(.tertiary)
        }
      }
      .clipped()
      .accessibilityHidden(true)
      .task(id: tiles) {
        guard let tiles else { return }
        async let light = CampusMapSnapshot.image(of: style, isDark: false, tiles: tiles)
        async let dark = CampusMapSnapshot.image(of: style, isDark: true, tiles: tiles)
        guard let light = await light, let dark = await dark, !Task.isCancelled else { return }
        withAnimation(.smooth(duration: 0.2)) { images = Images(light: light, dark: dark) }
      }
  }

  private func picture(_ image: UIImage) -> some View {
    Image(uiImage: image)
      .resizable()
      .scaledToFill()
  }
}

@MainActor
private enum CampusMapSnapshot {
  static let size = CGSize(width: 176, height: 132)
  /// The duck pond with the roads and buildings around it: water, green, and every kind of road.
  private static let center = CLLocationCoordinate2D(latitude: 36.3672, longitude: 127.3632)
  private static let zoom = 14.6

  private static let cache = NSCache<NSURL, UIImage>()

  static func image(of style: CampusMapStyle, isDark: Bool, tiles: CampusMapTiles) async -> UIImage? {
    guard let url = try? style.fileURL(isDark: isDark, tiles: tiles) else { return nil }
    if let image = cache.object(forKey: url as NSURL) { return image }

    let options = MLNMapSnapshotOptions(
      styleURL: url,
      camera: MLNMapCamera(lookingAtCenter: center, altitude: 1000, pitch: 0, heading: 0),
      size: size
    )
    options.zoomLevel = zoom
    options.showsLogo = false
    // The screen credits the map once, below the pictures.
    options.showsAttribution = false

    let snapshotter = MLNMapSnapshotter(options: options)
    let image: UIImage? = await withCheckedContinuation { continuation in
      snapshotter.start { snapshot, _ in
        continuation.resume(returning: snapshot?.image)
      }
    }
    // Keeps the snapshotter until it has answered; released early, it never does.
    withExtendedLifetime(snapshotter) {}
    if let image { cache.setObject(image, forKey: url as NSURL) }
    return image
  }
}
