//
//  CampusRoute.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// A walk or a drive from one point to another along the roads and paths around campus.
public struct CampusRoute: Hashable, Sendable {
  public struct Point: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
      self.latitude = latitude
      self.longitude = longitude
    }
  }

  public let start: Point
  public let end: Point
  /// The part along roads and paths. It begins and ends at the ones nearest `start` and `end`,
  /// which may themselves be inside a building.
  public let path: [Point]
  /// Metres; for a walk, with the way to and from `path`.
  public let distance: Double
  /// Seconds; for a walk, with the way to and from `path`.
  public let duration: TimeInterval

  public init(
    start: Point,
    end: Point,
    path: [Point],
    distance: Double,
    duration: TimeInterval
  ) {
    self.start = start
    self.end = end
    self.path = path
    self.distance = distance
    self.duration = duration
  }

  /// The same walk the other way. Not for drives, which have one-way roads.
  public var reversed: CampusRoute {
    CampusRoute(start: end, end: start, path: path.reversed(), distance: distance, duration: duration)
  }
}
