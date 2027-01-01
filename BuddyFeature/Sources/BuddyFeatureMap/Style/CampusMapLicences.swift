//
//  CampusMapLicences.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// The licences of the map's data, and of what it bundles: the styles and their fonts. Those are kept
/// beside their files, since the licences ask to travel with them.
public enum CampusMapLicences {
  /// Whose data the map is drawn from, and where its terms are.
  public struct DataSource: Identifiable, Sendable {
    public let name: String
    public let url: URL

    public var id: URL { url }

    static let openStreetMap = Self(name: "OpenStreetMap", url: URL(string: "https://www.openstreetmap.org/copyright")!)
    static let openMapTiles = Self(name: "OpenMapTiles", url: URL(string: "https://openmaptiles.org/")!)
    static let mapTiler = Self(name: "MapTiler", url: URL(string: "https://www.maptiler.com/copyright/")!)
  }

  public static let data: [DataSource] = [.openStreetMap, .openMapTiles, .mapTiler]

  /// A folder of text files, each named after what it covers.
  public static var folder: URL? {
    Bundle.module.url(forResource: "MapAssets/licences", withExtension: nil)
  }
}
