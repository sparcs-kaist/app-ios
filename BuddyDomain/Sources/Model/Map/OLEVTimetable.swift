//
//  OLEVTimetable.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation

/// The OLEV campus shuttle: a one-way loop through fixed stops, departing the first stop at set times on
/// weekdays (https://www.kaist.ac.kr/kr/html/kaist/01140203.html). Its times are campus time, wherever the
/// phone's clock is set to.
public struct OLEVTimetable: Hashable, Sendable {
  public struct Stop: Hashable, Sendable {
    public let placeID: String
    /// Minutes after the bus leaves the first stop.
    public let offset: Int
    /// The road from this stop to the next one (the last stop's leads back to the first); empty when
    /// unknown.
    public let path: [PathPoint]

    public init(placeID: String, offset: Int, path: [PathPoint] = []) {
      self.placeID = placeID
      self.offset = offset
      self.path = path
    }
  }

  public struct PathPoint: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
      self.latitude = latitude
      self.longitude = longitude
    }
  }

  /// The buses of the days that share a timetable.
  public struct Service: Hashable, Sendable {
    /// `Calendar` weekdays it runs on.
    public let days: Set<Int>
    /// Departures from the first stop, in minutes since midnight.
    public let departures: [Int]

    public init(days: Set<Int>, departures: [Int]) {
      self.days = days
      self.departures = departures.sorted()
    }
  }

  public let services: [Service]
  /// Each stop once, in riding order.
  public let stops: [Stop]
  /// Minutes until the bus is back at the first stop; nil when it ends at the last one.
  public let loopDuration: Int?

  public init(services: [Service], stops: [Stop], loopDuration: Int? = nil) {
    self.services = services
    self.stops = stops
    self.loopDuration = loopDuration
  }

  public init(departures: [Int], stops: [Stop], serviceDays: Set<Int> = [2, 3, 4, 5, 6]) {
    self.init(services: [Service(days: serviceDays, departures: departures)], stops: stops)
  }

  /// No buses and no stops, until the real timetable is known.
  public static let empty = OLEVTimetable(services: [], stops: [])

  func departures(on weekday: Int) -> [Int] {
    services.first { $0.days.contains(weekday) }?.departures ?? []
  }

  public func contains(placeID: String) -> Bool {
    stops.contains { $0.placeID == placeID }
  }

  public func scheduledArrivals(at placeID: String, on date: Date, calendar: Calendar = .kaist) -> [Date] {
    guard let stop = stops.first(where: { $0.placeID == placeID }) else { return [] }
    let startOfDay = calendar.startOfDay(for: date)
    return departures(on: calendar.component(.weekday, from: date)).compactMap {
      calendar.date(byAdding: .minute, value: $0 + stop.offset, to: startOfDay)
    }
  }

  /// Every bus of the first day that still has one to come, those gone by included. Empty when none is
  /// coming within a week.
  public func departuresOfNextServiceDay(at placeID: String, after date: Date, calendar: Calendar = .kaist) -> [Date] {
    for dayOffset in 0...7 {
      guard let day = calendar.date(byAdding: .day, value: dayOffset, to: date) else { continue }
      let times = scheduledArrivals(at: placeID, on: day, calendar: calendar)
      if times.contains(where: { $0 > date }) { return times }
    }
    return []
  }

  /// The bus that just left `placeID`, the next one and the one after, as the stop sign shows them.
  public func arrivals(at placeID: String, around date: Date, calendar: Calendar = .kaist) -> OLEVArrivals {
    guard contains(placeID: placeID) else {
      return OLEVArrivals(previous: nil, upcoming: [])
    }

    var times: [Date] = []
    let startOfToday = calendar.startOfDay(for: date)
    // Today and the next week, so "no more buses" rolls over to the next service day.
    for dayOffset in 0...7 {
      guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { continue }
      times += scheduledArrivals(at: placeID, on: day, calendar: calendar)
      if times.filter({ $0 > date }).count >= 2 { break }
    }

    return OLEVArrivals(
      previous: times.last { $0 <= date && calendar.isDate($0, inSameDayAs: date) },
      upcoming: Array(times.filter { $0 > date }.prefix(2))
    )
  }

  /// Where each running bus is right now, as a fraction between two consecutive stops.
  public func buses(at date: Date, calendar: Calendar = .kaist) -> [OLEVBusPosition] {
    guard let end = loopDuration ?? stops.last?.offset else { return [] }
    let minute = Double(calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date))
      + Double(calendar.component(.second, from: date)) / 60

    return departures(on: calendar.component(.weekday, from: date)).compactMap { departure in
      let elapsed = minute - Double(departure)
      guard elapsed >= 0, elapsed < Double(end) else { return nil }
      guard let index = stops.lastIndex(where: { Double($0.offset) <= elapsed }) else { return nil }
      // Past the last stop a loop heads back to the first one.
      let isLast = index == stops.count - 1
      let from = stops[index].offset, to = isLast ? end : stops[index + 1].offset
      let fraction = (elapsed - Double(from)) / Double(to - from)
      return OLEVBusPosition(
        departure: departure,
        fromStopIndex: index,
        toStopIndex: isLast ? 0 : index + 1,
        fraction: fraction
      )
    }
  }
}

public struct OLEVArrivals: Hashable, Sendable {
  public let previous: Date?
  public let upcoming: [Date]

  public init(previous: Date?, upcoming: [Date]) {
    self.previous = previous
    self.upcoming = upcoming
  }

  public var next: Date? { upcoming.first }
}

public struct OLEVBusPosition: Identifiable, Hashable, Sendable {
  public var id: Int { departure }
  public let departure: Int
  public let fromStopIndex: Int
  public let toStopIndex: Int
  public let fraction: Double
}
