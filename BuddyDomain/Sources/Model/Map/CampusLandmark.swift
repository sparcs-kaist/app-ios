//
//  CampusLandmark.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// A building or sculpture the map shows as a 3D model.
public struct CampusLandmark: Identifiable, Hashable, Sendable {
  public let id: String
  /// Where the model's origin stands.
  public let latitude: Double
  public let longitude: Double
  /// Degrees clockwise from north that the model is turned.
  public let bearing: Double
  /// Metres to one unit of the model.
  public let scale: Double
  /// Its USDZ, on this device. The name changes with the contents.
  public let modelURL: URL

  public init(id: String, latitude: Double, longitude: Double, bearing: Double, scale: Double, modelURL: URL) {
    self.id = id
    self.latitude = latitude
    self.longitude = longitude
    self.bearing = bearing
    self.scale = scale
    self.modelURL = modelURL
  }
}
