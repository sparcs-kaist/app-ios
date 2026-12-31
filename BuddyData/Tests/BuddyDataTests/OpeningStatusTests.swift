//
//  OpeningStatusTests.swift
//  BuddyDataTests
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation
import Testing
import BuddyDomain

@Suite("Opening status")
struct OpeningStatusTests {
  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar
  }()

  /// A Wednesday.
  private func time(_ hour: Int, _ minute: Int = 0) -> Date {
    Self.calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: hour, minute: minute))!
  }

  private func meal(_ kind: MealKind, _ serving: OpeningHours.Interval?, isServed: Bool = true) -> CafeteriaMeal {
    let course = CafeteriaCourse(id: kind.id, name: nil, dishes: ["백미밥"], price: 5000)
    return CafeteriaMeal(kind: kind, serving: serving, courses: isServed ? [course] : [])
  }

  @Test("weekly hours warn half an hour before opening and before closing")
  func weeklyHours() {
    let hours = OpeningHours.everyDay(.init((9, 0), (18, 0)))
    let status = { hours.status(at: $0, calendar: Self.calendar) }
    #expect(status(time(8, 29)) == .closed(opens: 540, dayOffset: 0))
    #expect(status(time(8, 30)) == .openingSoon(opens: 540))
    #expect(status(time(9)) == .open(closes: 1080))
    #expect(status(time(17, 29)) == .open(closes: 1080))
    #expect(status(time(17, 30)) == .closingSoon(closes: 1080))
    #expect(status(time(18)) == .closed(opens: 540, dayOffset: 1))
  }

  @Test("hours split at midnight go on into the next day")
  func pastMidnight() {
    // 18:00 to 02:00 every day.
    let hours = OpeningHours.everyDay(.init((0, 0), (2, 0)), .init((18, 0), (24, 0)))
    let status = { hours.status(at: $0, calendar: Self.calendar) }
    #expect(status(time(17, 45)) == .openingSoon(opens: 1080))
    #expect(status(time(23, 45)) == .open(closes: 1440 + 120))
    #expect(status(time(0, 15)) == .open(closes: 120))
    #expect(status(time(1, 40)) == .closingSoon(closes: 120))
    #expect(status(time(2)) == .closed(opens: 1080, dayOffset: 0))
  }

  @Test("a place that does close at midnight still warns, as does one that opens then")
  func closesAtMidnight() {
    let evenings = OpeningHours.everyDay(.init((18, 0), (24, 0)))
    #expect(evenings.status(at: time(23, 45), calendar: Self.calendar) == .closingSoon(closes: 1440))
    let nights = OpeningHours.everyDay(.init((0, 0), (6, 0)))
    #expect(nights.status(at: time(23, 45), calendar: Self.calendar) == .openingSoon(opens: 1440))
  }

  @Test("open all night until the weekend, or always")
  func openForDays() {
    // Wednesday noon; closes as Friday ends.
    #expect(OpeningHours.weekdays(.allDay).status(at: time(12), calendar: Self.calendar) == .open(closes: 3 * 1440))
    #expect(OpeningHours.everyDay(.allDay).status(at: time(12), calendar: Self.calendar) == .alwaysOpen)
    let halves = OpeningHours.everyDay(.init((0, 0), (12, 0)), .init((12, 0), (24, 0)))
    #expect(halves.status(at: time(11, 45), calendar: Self.calendar) == .alwaysOpen)
  }

  @Test("finds the next opening day, up to the same day next week")
  func nextOpeningDay() {
    let mondays = OpeningHours(weekly: [2: [.init((9, 0), (18, 0))]])
    #expect(mondays.status(at: time(12), calendar: Self.calendar) == .closed(opens: 540, dayOffset: 5))
    let wednesdays = OpeningHours(weekly: [4: [.init((9, 0), (18, 0))]])
    #expect(wednesdays.status(at: time(20), calendar: Self.calendar) == .closed(opens: 540, dayOffset: 7))
    #expect(OpeningHours(weekly: [:]).status(at: time(12), calendar: Self.calendar) == .closed(opens: nil, dayOffset: 0))
  }

  @Test("goes by campus time wherever the device is")
  func campusTime() {
    // No calendar given, so on a machine outside Korea this fails if the device's is used.
    let hours = OpeningHours(weekly: [4: [.init((9, 0), (18, 0))]])
    #expect(hours.status(at: time(12)) == .open(closes: 1080))
    let menu = CafeteriaMenu(placeID: "west", date: time(0), meals: [meal(.lunch, .init((11, 30), (13, 30)))])
    #expect(menu.status(at: time(12)) == .open(closes: 810))
  }

  @Test("a cafeteria is open only while it serves a meal")
  func cafeteria() {
    let menu = CafeteriaMenu(placeID: "west", date: time(0), meals: [
      meal(.breakfast, .init((8, 0), (9, 30)), isServed: false),
      meal(.lunch, .init((11, 30), (13, 30))),
      meal(.dinner, .init((17, 0), (19, 0)))
    ])
    let status = { menu.status(at: $0, calendar: Self.calendar) }
    // Breakfast has hours but nothing on.
    #expect(status(time(8, 30)) == .closed(opens: 690, dayOffset: 0))
    #expect(status(time(11, 10)) == .openingSoon(opens: 690))
    #expect(status(time(12)) == .open(closes: 810))
    #expect(status(time(13, 15)) == .closingSoon(closes: 810))
    #expect(status(time(15)) == .closed(opens: 1020, dayOffset: 0))
    #expect(status(time(20)) == .closed(opens: nil, dayOffset: 0))
  }

  @Test("a cafeteria that gives no hours has no status")
  func cafeteriaWithoutHours() {
    let menu = CafeteriaMenu(placeID: "west", date: time(0), meals: [meal(.lunch, nil)])
    #expect(menu.status(at: time(12), calendar: Self.calendar) == nil)
  }
}
