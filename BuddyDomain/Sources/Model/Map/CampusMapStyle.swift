//
//  CampusMapStyle.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// How the campus map is drawn, chosen in Settings. The raw value names the style's files.
public enum CampusMapStyle: String, CaseIterable, Identifiable, Sendable {
  case cupertino
  case mountainView = "mountain-view"
  case austin
  case leonida
  case losSantos = "los-santos"
  case nightCity = "night-city"
  case overworld
  case simple

  /// The `UserDefaults.standard` key, shared by the setting and the map's `@AppStorage`.
  public static let storageKey = "map.style"

  public static let standard: Self = .cupertino

  public var id: Self { self }

  /// Los Santos and Night City are the maps of games, which have no light ones.
  public var isAlwaysDark: Bool { self == .losSantos || self == .nightCity }

  /// A name, the same in every language.
  public var title: String {
    switch self {
    case .cupertino: "Cupertino"
    case .mountainView: "Mountain View"
    case .austin: "Austin"
    case .leonida: "Leonida"
    case .losSantos: "Los Santos"
    case .nightCity: "Night City"
    case .overworld: "Overworld"
    case .simple: "Simple"
    }
  }
}
