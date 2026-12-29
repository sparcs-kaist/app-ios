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
  case simple

  /// The `UserDefaults.standard` key, shared by the setting and the map's `@AppStorage`.
  public static let storageKey = "map.style"

  public static let standard: Self = .cupertino

  public var id: Self { self }

  /// A name, the same in every language.
  public var title: String {
    switch self {
    case .cupertino: "Cupertino"
    case .mountainView: "Mountain View"
    case .austin: "Austin"
    case .leonida: "Leonida"
    case .simple: "Simple"
    }
  }
}
