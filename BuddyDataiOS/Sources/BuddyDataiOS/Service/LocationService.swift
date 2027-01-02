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

  private static let firstWait: Duration = .seconds(2)
  private static let longestWait: Duration = .seconds(60)

  public init() { }

  public func updates() -> AsyncStream<UserLocation> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
      let task = Task {
        // Asks for permission, and holds on to it for as long as this runs.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        var last: CLLocation?
        // The system can end the updates with an error. They are started again, later each time it does.
        var wait = Self.firstWait
        while !Task.isCancelled {
          do {
            for try await update in CLLocationUpdate.liveUpdates() {
              wait = Self.firstWait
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
          // A second time in a row, the last location may be long left.
          if wait > Self.firstWait {
            last = nil
            continuation.yield(.locating)
          }
          try? await Task.sleep(for: wait)
          wait = min(wait * 2, Self.longestWait)
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
