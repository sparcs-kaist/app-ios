//
//  TaxiRoomWeekListTests.swift
//  BuddyFeature
//

import Testing
import Foundation
import BuddyDomain
@testable import BuddyFeatureTaxi

@Suite("TaxiRoomWeekList Tests")
@MainActor
struct TaxiRoomWeekListTests {
  /// Friday 1 January 2027, 23:30 in Korea; still the afternoon in Europe.
  private let now = Date(timeIntervalSince1970: 1_798_813_800)

  @Test("Rides past the week follow it, each day on its own")
  func laterDays() {
    let list = list(departingAfter: [0, 7 * 24 * 60, 12 * 24 * 60])
    #expect(list.sections.map(\.id) == ["2027-1-1", "2027-1-8", "2027-1-13"])
    // A weekday alone would read as this week's.
    #expect(list.sections[0].title == now.koreaWeekdaySymbol)
    #expect(list.sections[1].title != list.sections[0].title)
  }

  @Test("Days change at midnight in Korea")
  func koreaMidnight() {
    let list = list(departingAfter: [0, 40])
    #expect(list.sections.map(\.id) == ["2027-1-1", "2027-1-2"])
  }

  private func list(departingAfter minutes: [Int]) -> TaxiRoomWeekList {
    let rooms = minutes.map { minutes in
      let room = TaxiRoom.mock
      return TaxiRoom(
        id: "\(minutes)", title: room.title, source: room.source, destination: room.destination,
        departAt: now.addingTimeInterval(TimeInterval(minutes * 60)), participants: [], madeAt: now,
        capacity: 4, settlementTotal: nil, isDeparted: false, isOver: nil
      )
    }
    let week = (0..<7).compactMap { Calendar.korea.date(byAdding: .day, value: $0, to: now) }
    return TaxiRoomWeekList(
      rooms: rooms, week: week, source: nil, destination: nil, emptyDescription: "",
      onSelectRoom: { _ in }, onCreateRoom: {}, onClearSelection: {}
    )
  }
}
