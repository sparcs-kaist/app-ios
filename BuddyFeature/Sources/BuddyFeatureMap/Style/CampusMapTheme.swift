//
//  CampusMapTheme.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import UIKit
import BuddyDomain

/// What a style draws over the map in its own way: the places, the routes and the user.
struct CampusMapTheme {
  enum MarkerShape {
    case round
    /// A square with two opposite corners cut off.
    case cut
    /// A cloth hung from a bar, which stands on a pole when in focus.
    case banner
    /// A ringed disc with a small tail, and a plain drop when in focus.
    case pin
    /// A drop, whose point is on the place.
    case drop
    /// The symbol alone, edged to stand out from the map.
    case bare
  }

  let markerShape: MarkerShape
  /// Nil for the colour of the place's category.
  let markerFill: UIColor?
  let markerOutline: UIColor
  let markerIcon: UIColor
  /// The place in focus; nil for the colour of its category.
  let selectedFill: UIColor?
  let selectedIcon: UIColor
  /// Nil for the colour of the place's category.
  let label: UIColor?
  let shuttle: UIColor
  let directions: UIColor
  let location: UIColor
  /// What sets names and lines apart from the map under them.
  let casing: UIColor
  /// Draws the way on foot as a trail of edged blocks, in place of dots.
  var walksInBlocks = false
  /// Sets each step of the way on foot apart from the map.
  var walkEdge: UIColor?
  /// Under the lines of rides; nil for `casing`.
  var rideCasing: UIColor?
  var palette: @Sendable (CampusPlaceCategory) -> PlacePalette = { $0.palette }

  /// Dark icons in a pale ring, mint for a mission's route, and hot pink for the player's own. The
  /// map turns light by day and dark by night, and takes the names and casing with it.
  static func leonida(isDark: Bool) -> CampusMapTheme {
    CampusMapTheme(
      markerShape: .round,
      markerFill: UIColor(hex: 0x17142E),
      markerOutline: UIColor(hex: 0xF4EBE4),
      markerIcon: .white,
      selectedFill: UIColor(hex: 0xF7549B),
      selectedIcon: .white,
      label: UIColor(hex: isDark ? 0xECEEFA : 0x2A3152),
      shuttle: UIColor(hex: isDark ? 0x4FE3C4 : 0x12B596),
      directions: UIColor(hex: isDark ? 0xFF6FB0 : 0xF0408F),
      location: UIColor(hex: 0x8F6FF0),
      casing: UIColor(hex: isDark ? 0x121438 : 0xF0F3F7)
    )
  }

  /// White icons on black, yellow for a mission's route, and purple for the player's own.
  static let losSantos = CampusMapTheme(
    markerShape: .round,
    markerFill: UIColor(hex: 0x0D0D0D),
    markerOutline: UIColor(hex: 0x0D0D0D),
    markerIcon: .white,
    selectedFill: .white,
    selectedIcon: UIColor(hex: 0x0D0D0D),
    label: UIColor(hex: 0xEDEDED),
    shuttle: UIColor(hex: 0xF0C74F),
    directions: UIColor(hex: 0xA34DF2),
    location: .systemBlue,
    casing: UIColor(hex: 0x0D0D0D)
  )

  /// Cyan icons on navy, the pale line of the metro for the shuttle, yellow for the way to go, and
  /// green for the player.
  static let nightCity = CampusMapTheme(
    markerShape: .cut,
    markerFill: UIColor(hex: 0x051229),
    markerOutline: UIColor(hex: 0x3EC9DC),
    markerIcon: UIColor(hex: 0x7DEBF5),
    selectedFill: UIColor(hex: 0xFCEE0A),
    selectedIcon: UIColor(hex: 0x051229),
    label: UIColor(hex: 0xD8F7FB),
    shuttle: UIColor(hex: 0xF2E4DF),
    directions: UIColor(hex: 0xFCE34D),
    location: UIColor(hex: 0x1FE08A),
    casing: UIColor(hex: 0x051229)
  )

  /// Banners in their categories' colours, as players mark places on a map, gold for the shuttle's
  /// rails, the red of a treasure map for the way to go, and diamond for the player.
  static let overworld = CampusMapTheme(
    markerShape: .banner,
    markerFill: nil,
    markerOutline: UIColor(hex: 0x1E1611),
    markerIcon: .white,
    selectedFill: nil,
    selectedIcon: .white,
    label: .white,
    shuttle: UIColor(hex: 0xFAEE4D),
    directions: UIColor(hex: 0xFF4038),
    location: UIColor(hex: 0x3FD6CF),
    casing: UIColor(hex: 0x1E1611),
    walksInBlocks: true,
    walkEdge: UIColor(hex: 0xFFF4E0)
  )

  /// After Google Maps: each kind of place in Google's colour for it, and red for the one in focus.
  static func mountainView(isDark: Bool) -> CampusMapTheme {
    CampusMapTheme(
      markerShape: .pin,
      markerFill: nil,
      markerOutline: isDark ? UIColor(hex: 0x1C2A40) : .white,
      markerIcon: .white,
      selectedFill: UIColor(hex: 0xEA4335),
      selectedIcon: .white,
      label: nil,
      shuttle: UIColor(hex: isDark ? 0x7FA6FF : 0x1A73E8),
      directions: UIColor(hex: isDark ? 0x8C9BFF : 0x430FEE),
      location: UIColor(hex: 0x4285F4),
      casing: isDark ? UIColor(hex: 0x1C2A40) : .white,
      walkEdge: UIColor(hex: isDark ? 0x1B1F5E : 0x1A0670),
      rideCasing: UIColor(hex: isDark ? 0x1B1F5E : 0x1A0670),
      palette: { $0.googlePalette }
    )
  }

  /// After the map in a Tesla: slate pins that keep out of the way, a blue route, and red for the
  /// place in focus and the user.
  static func austin(isDark: Bool) -> CampusMapTheme {
    CampusMapTheme(
      markerShape: .drop,
      markerFill: UIColor(hex: isDark ? 0xA3A8B0 : 0x565C64),
      markerOutline: UIColor(hex: isDark ? 0x14161B : 0xF4F4F5),
      markerIcon: isDark ? UIColor(hex: 0x14161B) : .white,
      selectedFill: UIColor(hex: 0xE31937),
      selectedIcon: .white,
      label: UIColor(hex: isDark ? 0xD3D6DB : 0x3F444B),
      shuttle: UIColor(hex: isDark ? 0x3D7BFF : 0x1F5BE0),
      directions: UIColor(hex: isDark ? 0x3D7BFF : 0x1F5BE0),
      location: UIColor(hex: 0xE31937),
      casing: UIColor(hex: isDark ? 0x14161B : 0xF4F4F5)
    )
  }

  /// After OpenStreetMap's own map: symbols alone, in the ink of their kind.
  static func simple(isDark: Bool) -> CampusMapTheme {
    CampusMapTheme(
      markerShape: .bare,
      markerFill: nil,
      markerOutline: isDark ? UIColor(hex: 0x1B1F24) : .white,
      markerIcon: .white,
      selectedFill: nil,
      selectedIcon: .white,
      label: nil,
      shuttle: UIColor(hex: isDark ? 0x4DB8F0 : 0x0083C4),
      directions: UIColor(hex: isDark ? 0xE07BE0 : 0xAC39AC),
      location: .systemBlue,
      casing: isDark ? UIColor(hex: 0x1B1F24) : .white,
      palette: { $0.openStreetMapPalette }
    )
  }
}

extension CampusMapStyle {
  /// Nil for Cupertino, whose look is the one everything is drawn in unless a theme says otherwise.
  func theme(isDark: Bool) -> CampusMapTheme? {
    switch self {
    case .leonida: .leonida(isDark: isDark)
    case .losSantos: .losSantos
    case .nightCity: .nightCity
    case .overworld: .overworld
    case .mountainView: .mountainView(isDark: isDark)
    case .austin: .austin(isDark: isDark)
    case .simple: .simple(isDark: isDark)
    case .cupertino: nil
    }
  }
}
