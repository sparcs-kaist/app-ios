//
//  CampusMapAppearance.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// Whether the campus map is light or dark, chosen in Settings.
public enum CampusMapAppearance: String, CaseIterable, Identifiable, Sendable {
  /// Whatever the rest of the app is in.
  case system
  case light
  case dark

  /// The `UserDefaults.standard` key, shared by the setting and the map's `@AppStorage`.
  public static let storageKey = "map.appearance"

  public static let standard: Self = .system

  public var id: Self { self }
}
