//
//  CampusMapLicences.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// The licences of what the map bundles: the styles and their fonts. Kept beside those files,
/// since the licences ask to travel with them.
public enum CampusMapLicences {
  /// A folder of text files, each named after what it covers.
  public static var folder: URL? {
    Bundle.module.url(forResource: "MapAssets/licences", withExtension: nil)
  }
}
