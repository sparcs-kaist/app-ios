//
//  CampusLocationProblem.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import UIKit
import BuddyDomain

/// Why the map can't show where the user is.
enum CampusLocationProblem {
  case denied
  case imprecise
  case offCampus

  var title: String {
    switch self {
    case .denied: String(localized: "Location Access Is Off", bundle: .module)
    case .imprecise: String(localized: "Precise Location Is Off", bundle: .module)
    case .offCampus: String(localized: "You're Off Campus", bundle: .module)
    }
  }

  var message: String {
    switch self {
    case .denied: String(localized: "Allow Buddy to use your location in Settings.", bundle: .module)
    case .imprecise: String(localized: "Turn on Precise Location for Buddy in Settings.", bundle: .module)
    case .offCampus: String(localized: "Your location is outside the campus map.", bundle: .module)
    }
  }

  var isSolvedInSettings: Bool { self != .offCampus }
}

extension CampusMapViewModelProtocol {
  /// Nil while the location is known, or still being looked for.
  var locationProblem: CampusLocationProblem? {
    switch userLocation {
    case .locating: nil
    case .denied: .denied
    case .imprecise: .imprecise
    case .found: currentLocation == nil ? .offCampus : nil
    }
  }
}

extension URL {
  /// The app's own page in Settings.
  static var appSettings: URL { URL(string: UIApplication.openSettingsURLString)! }
}
