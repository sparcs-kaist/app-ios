//
//  LocationService.swift
//  BuddyDataiOS
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import CoreLocation
import Foundation
import os
import BuddyDomain

private let logger = Logger(subsystem: "org.sparcs.soap", category: "LocationService")

public struct LocationService: LocationServiceProtocol {
  /// Metres. Anything less is mostly noise.
  private static let smallestMove: CLLocationDistance = 3
  /// Metres. Anything worse could be on the other side of campus.
  private static let worstAccuracy: CLLocationAccuracy = 200

  public init() { }

  public func updates() -> AsyncStream<UserLocation> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
      let task = Task {
        // Asks for permission, and holds on to it for as long as this runs.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        var last: CLLocation?
        do {
          for try await update in CLLocationUpdate.liveUpdates() {
            if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
              last = nil
              continuation.yield(.denied)
            } else if update.accuracyLimited {
              last = nil
              continuation.yield(.imprecise)
            } else if let location = update.location, location.horizontalAccuracy >= 0,
                      location.horizontalAccuracy <= Self.worstAccuracy {
              if let last, location.distance(from: last) < Self.smallestMove { continue }
              last = location
              continuation.yield(.found(CampusRoute.Point(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
              )))
            } else if last == nil {
              continuation.yield(.locating)
            }
          }
        } catch {
          logger.error("Location unavailable: \(error.localizedDescription, privacy: .public)")
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
