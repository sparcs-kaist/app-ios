//
//  CampusMapAppearance+Presentation.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain

extension CampusMapAppearance {
  var title: String {
    switch self {
    case .system: String(localized: "System", bundle: .module)
    case .light: String(localized: "Light", bundle: .module)
    case .dark: String(localized: "Dark", bundle: .module)
    }
  }

  /// Nil to follow the system.
  var colorScheme: ColorScheme? {
    switch self {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }

  /// The colour scheme of the map in `style`, some of which have only one; nil for the system's.
  func colorScheme(in style: CampusMapStyle) -> ColorScheme? {
    style.isAlwaysDark ? .dark : colorScheme
  }
}
