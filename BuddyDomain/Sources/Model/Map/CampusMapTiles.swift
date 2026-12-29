//
//  CampusMapTiles.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// The campus map's vector tiles from the active map release, downloaded to this device.
public struct CampusMapTiles: Hashable, Sendable {
  public struct Bounds: Hashable, Sendable {
    public let west: Double
    public let south: Double
    public let east: Double
    public let north: Double

    public init(west: Double, south: Double, east: Double, north: Double) {
      self.west = west
      self.south = south
      self.east = east
      self.north = north
    }
  }

  /// A PMTiles archive. Its name changes with its contents.
  public let fileURL: URL
  /// What the tiles cover; there is nothing to show beyond it.
  public let bounds: Bounds

  public init(fileURL: URL, bounds: Bounds) {
    self.fileURL = fileURL
    self.bounds = bounds
  }
}
