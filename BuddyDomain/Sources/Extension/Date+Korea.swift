//
//  Date+Korea.swift
//  BuddyDomain
//

import Foundation

public extension TimeZone {
  /// Taxis leave in Korea, so a ride's day and time are Korea's wherever the phone is.
  static let korea = TimeZone(identifier: "Asia/Seoul")!

  /// Whether the phone's clock shows a different time from Korea's.
  static var isAwayFromKorea: Bool {
    TimeZone.current.secondsFromGMT() != korea.secondsFromGMT()
  }
}

public extension Calendar {
  /// The user's calendar, in Korea's time zone.
  static var korea: Calendar {
    var calendar = Calendar.current
    calendar.timeZone = .korea
    return calendar
  }
}

public extension Date.FormatStyle {
  /// This style, in Korea's time zone.
  var inKorea: Self {
    var style = self
    style.timeZone = .korea
    return style
  }
}

public extension Date {
  /// The time of day in Korea, e.g. "3:30 PM" or "15:30".
  var koreaTimeString: String {
    formatted(Date.FormatStyle(date: .omitted, time: .shortened).inKorea)
  }
}
