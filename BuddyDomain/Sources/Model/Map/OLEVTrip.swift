//
//  OLEVTrip.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

/// One ride on the shuttle.
public struct OLEVRide: Hashable, Sendable {
  /// Indices into the timetable's stops.
  public let boardingStop: Int
  public let alightingStop: Int
  public let departs: Date
  public let arrives: Date

  public init(boardingStop: Int, alightingStop: Int, departs: Date, arrives: Date) {
    self.boardingStop = boardingStop
    self.alightingStop = alightingStop
    self.departs = departs
    self.arrives = arrives
  }
}

/// A way by shuttle: a walk to a stop, a ride and a walk from another.
public struct OLEVTrip: Hashable, Sendable {
  /// How early to be at the stop.
  static let margin: TimeInterval = 60

  public let walkToStop: CampusRoute
  public let ride: OLEVRide
  public let walkFromStop: CampusRoute

  public init(walkToStop: CampusRoute, ride: OLEVRide, walkFromStop: CampusRoute) {
    self.walkToStop = walkToStop
    self.ride = ride
    self.walkFromStop = walkFromStop
  }

  /// The last moment to set off and still catch the bus.
  public var leaves: Date {
    ride.departs.addingTimeInterval(-walkToStop.duration - Self.margin)
  }

  public var arrives: Date {
    ride.arrives.addingTimeInterval(walkFromStop.duration)
  }
}

extension OLEVTimetable {
  /// The ride that gets there soonest today, setting off at `date` or later, or nil when no bus is
  /// left or none saves any walking. Walking counts twice, so a longer ride beats a long walk that
  /// saves a minute.
  /// - Parameters:
  ///   - walksToStops: Seconds on foot to each of `stops`, or nil where there is no way.
  ///   - walksFromStops: Seconds on foot from each of `stops` to the destination.
  ///   - directWalk: Seconds on foot all the way.
  public func quickestRide(
    from date: Date,
    walksToStops: [TimeInterval?],
    walksFromStops: [TimeInterval?],
    directWalk: TimeInterval?,
    calendar: Calendar = .current
  ) -> OLEVRide? {
    guard walksToStops.count == stops.count, walksFromStops.count == stops.count else { return nil }
    let departures = departures(on: calendar.component(.weekday, from: date))
    let startOfDay = calendar.startOfDay(for: date)
    func time(_ minute: Int) -> Date? { calendar.date(byAdding: .minute, value: minute, to: startOfDay) }

    var best: (ride: OLEVRide, cost: TimeInterval)?
    for departure in departures {
      // Once round the loop, the way on is with the next bus to leave the first stop.
      let back = loopDuration.map { departure + $0 }
      let next = back.flatMap { back in departures.first { $0 >= back } }

      for (boarding, walkTo) in walksToStops.enumerated() {
        guard let walkTo, let departs = time(departure + stops[boarding].offset),
              departs.addingTimeInterval(-walkTo - OLEVTrip.margin) >= date else { continue }

        for (alighting, walkFrom) in walksFromStops.enumerated() where alighting != boarding {
          let minute = if alighting > boarding {
            departure + stops[alighting].offset
          } else if alighting == 0 {
            back
          } else {
            back == nil ? nil : next.map { $0 + stops[alighting].offset }
          }
          guard let walkFrom, walkTo + walkFrom < directWalk ?? .infinity,
                let arrives = minute.flatMap(time) else { continue }
          let cost = arrives.timeIntervalSince(date) + walkFrom + walkTo + walkFrom
          guard cost < best?.cost ?? .infinity else { continue }
          best = (OLEVRide(boardingStop: boarding, alightingStop: alighting, departs: departs, arrives: arrives), cost)
        }
      }
    }
    return best?.ride
  }
}
