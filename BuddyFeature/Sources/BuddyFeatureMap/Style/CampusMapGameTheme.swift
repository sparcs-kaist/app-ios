//
//  CampusMapGameTheme.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import UIKit
import BuddyDomain

/// What a style after a game's map draws over the map in place of the categories' colours and the
/// system's blue.
struct CampusMapGameTheme {
  enum MarkerShape {
    case round
    /// A square with two opposite corners cut off.
    case cut
  }

  let markerShape: MarkerShape
  let markerFill: UIColor
  let markerOutline: UIColor
  let markerIcon: UIColor
  /// The place in focus.
  let selectedFill: UIColor
  let selectedIcon: UIColor
  let label: UIColor
  let shuttle: UIColor
  let directions: UIColor
  let location: UIColor
  /// What sets names and lines apart from the map under them.
  let casing: UIColor

  /// White icons on black, yellow for a mission's route, and purple for the player's own.
  static let losSantos = CampusMapGameTheme(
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
  static let nightCity = CampusMapGameTheme(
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
}

extension CampusMapStyle {
  /// Nil for the styles that aren't after a game's map.
  var gameTheme: CampusMapGameTheme? {
    switch self {
    case .losSantos: .losSantos
    case .nightCity: .nightCity
    case .cupertino, .mountainView, .austin, .leonida, .simple: nil
    }
  }
}
