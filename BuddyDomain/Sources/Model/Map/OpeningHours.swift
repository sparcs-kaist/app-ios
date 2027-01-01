//
//  OpeningHours.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation

/// Weekly opening hours, keyed by `Calendar` weekday (1 = Sunday … 7 = Saturday).
///
/// Mirrors the `sun: [0900, 1800]` rows in the POI sheet: a day with no intervals is closed. Holidays
/// and other days that differ from their weekday are in `special`.
public struct OpeningHours: Hashable, Sendable {
  public struct Interval: Hashable, Sendable {
    /// Minutes since midnight.
    public let opens: Int
    /// Minutes since midnight; 1440 means midnight at the end of the day.
    public let closes: Int

    public init(opens: Int, closes: Int) {
      self.opens = opens
      self.closes = closes
    }

    public init(_ opens: (Int, Int), _ closes: (Int, Int)) {
      self.init(opens: opens.0 * 60 + opens.1, closes: closes.0 * 60 + closes.1)
    }

    public static let allDay = Interval(opens: 0, closes: 1440)
  }

  /// The hours of one date, in place of its weekday's.
  public struct SpecialDay: Hashable, Sendable {
    public let intervals: [Interval]
    public let isHoliday: Bool
    /// The holiday, or why the hours differ.
    public let name: String?

    public init(intervals: [Interval], isHoliday: Bool = false, name: String? = nil) {
      self.intervals = intervals
      self.isHoliday = isHoliday
      self.name = name
    }
  }

  public let weekly: [Int: [Interval]]
  /// Keyed by the date's midnight on campus.
  public let special: [Date: SpecialDay]

  public init(weekly: [Int: [Interval]], special: [Date: SpecialDay] = [:]) {
    self.weekly = weekly
    self.special = special
  }

  public static func everyDay(_ intervals: Interval...) -> OpeningHours {
    OpeningHours(weekly: Dictionary(uniqueKeysWithValues: (1...7).map { ($0, intervals) }))
  }

  public static func weekdays(_ intervals: Interval..., saturday: [Interval] = [], sunday: [Interval] = []) -> OpeningHours {
    var weekly = Dictionary(uniqueKeysWithValues: (2...6).map { ($0, intervals) })
    weekly[7] = saturday
    weekly[1] = sunday
    return OpeningHours(weekly: weekly)
  }

  public func intervals(on weekday: Int) -> [Interval] {
    weekly[weekday] ?? []
  }

  public func specialDay(on date: Date, calendar: Calendar = .kaist) -> SpecialDay? {
    special[calendar.startOfDay(for: date)]
  }

  public func intervals(on date: Date, calendar: Calendar = .kaist) -> [Interval] {
    specialDay(on: date, calendar: calendar)?.intervals ?? intervals(on: calendar.component(.weekday, from: date))
  }

  public var isAlwaysOpen: Bool {
    (1...7).allSatisfy { intervals(on: $0) == [.allDay] }
  }

  /// Goes by campus time wherever the device is. Hours past midnight are split over two days, so
  /// one that ends as another begins is taken as going on.
  public func status(at date: Date, calendar: Calendar = .kaist) -> OpeningStatus {
    let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    // Minutes since today's midnight, for a week from now.
    let upcoming = (0...7)
      .flatMap { offset in
        let day = calendar.date(byAdding: .day, value: offset, to: date) ?? date
        return intervals(on: day, calendar: calendar).map {
          Interval(opens: $0.opens + offset * 1440, closes: $0.closes + offset * 1440)
        }
      }
      .filter { $0.closes > minute }
      .sorted { $0.opens < $1.opens }

    guard let first = upcoming.first else { return .closed(opens: nil, dayOffset: 0) }
    guard first.opens <= minute else {
      return first.opens - minute <= OpeningStatus.soon
        ? .openingSoon(opens: first.opens)
        : .closed(opens: first.opens % 1440, dayOffset: first.opens / 1440)
    }

    var closes = first.closes
    for next in upcoming.dropFirst() {
      guard next.opens <= closes else { break }
      closes = max(closes, next.closes)
    }
    if closes - minute >= 7 * 1440 { return .alwaysOpen }
    return closes - minute <= OpeningStatus.soon ? .closingSoon(closes: closes) : .open(closes: closes)
  }
}

public enum OpeningStatus: Hashable, Sendable {
  case alwaysOpen
  /// `closes` is minutes since today's midnight, so over 1440 when it closes on a later day.
  case open(closes: Int)
  case closingSoon(closes: Int)
  /// Still closed, but not for long. `opens` counts as `closes` does.
  case openingSoon(opens: Int)
  /// `opens` is minutes since midnight, `dayOffset` days from today; `nil` when it never opens.
  case closed(opens: Int?, dayOffset: Int)

  /// How many minutes ahead counts as soon.
  static let soon = 30

  /// Where `minute` falls in one day's intervals; nil once the last of them is over.
  init?(at minute: Int, in intervals: [OpeningHours.Interval]) {
    if let current = intervals.first(where: { $0.opens <= minute && minute < $0.closes }) {
      self = current.closes - minute <= Self.soon ? .closingSoon(closes: current.closes) : .open(closes: current.closes)
    } else if let next = intervals.filter({ $0.opens > minute }).min(by: { $0.opens < $1.opens }) {
      self = next.opens - minute <= Self.soon ? .openingSoon(opens: next.opens) : .closed(opens: next.opens, dayOffset: 0)
    } else {
      return nil
    }
  }

  public var isOpen: Bool {
    switch self {
    case .alwaysOpen, .open, .closingSoon: true
    case .openingSoon, .closed: false
    }
  }
}
