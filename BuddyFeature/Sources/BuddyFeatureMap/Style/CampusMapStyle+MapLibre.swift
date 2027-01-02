//
//  CampusMapStyle+MapLibre.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import CoreText
import Foundation
import BuddyDomain

extension CampusMapStyle {
  /// The style as a file MapLibre can load, drawing `tiles`. The bundled styles name their tiles
  /// and fonts as `{TILES}` and `{ASSETS}`, since neither place is known until the app runs.
  func fileURL(isDark: Bool, tiles: CampusMapTiles) throws -> URL {
    guard let assets = Bundle.module.url(forResource: "MapAssets", withExtension: nil) else {
      throw CocoaError(.fileNoSuchFile)
    }
    _ = Self.registeredFonts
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

  /// The font of the place names, one the style's own labels use.
  var labelFontName: String {
    switch self {
    case .cupertino, .austin, .leonida, .losSantos, .nightCity, .overworld: "Pretendard-SemiBold"
    case .mountainView, .simple: "Pretendard-Medium"
    }
  }

  /// Latin letters are drawn from the glyphs beside the styles. MapLibre draws Hangul itself, from
  /// the font `MLNIdeographicFontFamilyName` names in the app's Info.plist, which has to be
  /// registered before a map loads.
  private static let registeredFonts: Void = {
    let fonts = Bundle.module.urls(forResourcesWithExtension: "otf", subdirectory: "MapAssets/fonts") ?? []
    for font in fonts {
      CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil)
    }
  }()
}

private extension String {
  func trimmingSuffix(_ suffix: String) -> String {
    hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
  }
}
