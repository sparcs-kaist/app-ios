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
