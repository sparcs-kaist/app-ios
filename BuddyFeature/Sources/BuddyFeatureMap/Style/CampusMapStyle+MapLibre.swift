//
//  CampusMapStyle+MapLibre.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import UIKit
import BuddyDomain

extension CampusMapStyle {
  /// The style as a file MapLibre can load, drawing `tiles`. The bundled styles name their tiles
  /// and fonts as `{TILES}` and `{ASSETS}`, since neither place is known until the app runs.
  func fileURL(isDark: Bool, tiles: CampusMapTiles) throws -> URL {
    guard let assets = Bundle.module.url(forResource: "MapAssets", withExtension: nil) else {
      throw CocoaError(.fileNoSuchFile)
    }
    let name = "\(rawValue)-\(isDark || isAlwaysDark ? "dark" : "light")"
    let template = try String(contentsOf: assets.appending(path: "styles/\(name).json"), encoding: .utf8)
    let json = template
      .replacingOccurrences(of: "{TILES}", with: tiles.fileURL.absoluteString)
      .replacingOccurrences(of: "{ASSETS}", with: assets.absoluteString.trimmingSuffix("/"))

    // Named by the tiles too: a new map release is a new URL, which makes MapLibre load it.
    let release = tiles.fileURL.deletingPathExtension().lastPathComponent.prefix(12)
    let file = URL.temporaryDirectory.appending(path: "campus-\(name)-\(release).json")
    try json.write(to: file, atomically: true, encoding: .utf8)
    return file
  }

  /// Whether places are white icons on black, as in a game, rather than in their categories' colours.
  var hasMonochromeMarkers: Bool { self == .losSantos }

  /// The line of the shuttle, and of the way asked for. Los Santos has its game's colours: yellow
  /// for a mission's route and purple for the player's own.
  var shuttleColor: UIColor { self == .losSantos ? UIColor(red: 0.94, green: 0.78, blue: 0.31, alpha: 1) : .systemBlue }
  var directionsColor: UIColor { self == .losSantos ? UIColor(red: 0.64, green: 0.3, blue: 0.95, alpha: 1) : .systemBlue }
  /// What sets those lines apart from the roads under them.
  var lineCasingColor: UIColor { self == .losSantos ? UIColor(white: 0.05, alpha: 1) : .white }

  /// The font of the place names, one the style's own labels use.
  var labelFontName: String {
    switch self {
    case .cupertino, .austin, .leonida, .losSantos: "Inter-SemiBold"
    case .mountainView: "Roboto-Medium"
    case .simple: "NotoSansMedium"
    }
  }
}

private extension String {
  func trimmingSuffix(_ suffix: String) -> String {
    hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
  }
}
