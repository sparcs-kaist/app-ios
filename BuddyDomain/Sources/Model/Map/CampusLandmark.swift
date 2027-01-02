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
  /// Its packed model (`.lmk`), on this device. As with the files below, the name changes with the contents.
  public let modelURL: URL
  /// Its own light and shadows. It is drawn plainer without them.
  public let light: Light?
  /// The textures of brick, stone and the like by name, the same for every landmark.
  public let materials: [String: URL]

  public struct Light: Hashable, Sendable {
    /// What `windows` and `floors` are stretched over, in the model's units: x, y, z.
    public let bounds: [ClosedRange<Double>]
    /// The light on its walls and floors.
    public let day: URL?
    public let night: URL?
    /// What falls out of its windows at night.
    public let windows: URL?
    /// The shadows of what stands on its floors.
    public let floors: Floors?

    public init(bounds: [ClosedRange<Double>], day: URL?, night: URL?, windows: URL?, floors: Floors?) {
      self.bounds = bounds
      self.day = day
      self.night = night
      self.windows = windows
      self.floors = floors
    }
  }

  public struct Floors: Hashable, Sendable {
    public let url: URL
    /// Texels along each side of one floor.
    public let size: Int
    /// How high each floor is.
    public let levels: [Double]

    public init(url: URL, size: Int, levels: [Double]) {
      self.url = url
      self.size = size
      self.levels = levels
    }
  }

  public init(
    id: String, latitude: Double, longitude: Double, bearing: Double, scale: Double, modelURL: URL,
    light: Light? = nil, materials: [String: URL] = [:]
  ) {
    self.id = id
    self.latitude = latitude
    self.longitude = longitude
    self.bearing = bearing
    self.scale = scale
    self.modelURL = modelURL
    self.light = light
    self.materials = materials
  }
}
