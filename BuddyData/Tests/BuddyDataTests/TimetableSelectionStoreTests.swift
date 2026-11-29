//
//  TimetableSelectionStoreTests.swift
//  BuddyDataTests
//

import Foundation
import Testing
import BuddyDomain

/// The Timetable tab remembers the timetable last chosen in each semester.
@Suite("Timetable selection store")
struct TimetableSelectionStoreTests {
  private let suite = "TimetableSelectionStoreTests.\(UUID().uuidString)"

  private func store() -> TimetableSelectionStore {
    TimetableSelectionStore(defaults: UserDefaults(suiteName: suite)!)
  }

  private func semester(_ year: Int, _ type: SemesterType) -> Semester {
    Semester(year: year, semesterType: type, beginDate: .distantPast, endDate: .distantFuture,
             eventDate: Semester.mock.eventDate)
  }

  @Test func remembersEachSemesterSeparately() {
    defer { UserDefaults().removePersistentDomain(forName: suite) }
    let store = store()
    let spring = semester(2026, .spring)
    let autumn = semester(2026, .autumn)
    store.save(semester: spring, timetableID: 11)
    store.save(semester: autumn, timetableID: nil)
    store.save(semester: autumn, timetableID: 22)

    #expect(store.selection(for: spring)?.timetableID == 11)
    #expect(store.selection(for: autumn)?.timetableID == 22)
    #expect(store.selection?.matches(autumn) == true)
    #expect(store.selection(for: semester(2025, .autumn)) == nil)
  }

  @Test func myTableIsRememberedAsAChoice() throws {
    defer { UserDefaults().removePersistentDomain(forName: suite) }
    let store = store()
    let autumn = semester(2026, .autumn)
    store.save(semester: autumn, timetableID: 22)
    store.save(semester: autumn, timetableID: nil)
    let saved = try #require(store.selection(for: autumn))
    #expect(saved.timetableID == nil)
  }

  @Test func survivesANewStoreOnTheSameDefaults() {
    defer { UserDefaults().removePersistentDomain(forName: suite) }
    let spring = semester(2026, .spring)
    store().save(semester: spring, timetableID: 11)
    #expect(store().selection(for: spring)?.timetableID == 11)
  }

  @Test func selectionFromOlderBuildsCountsForItsSemester() throws {
    defer { UserDefaults().removePersistentDomain(forName: suite) }
    let defaults = UserDefaults(suiteName: suite)!
    let legacy = TimetableSelectionStore.Selection(year: 2026, semester: .spring, timetableID: 11)
    defaults.set(try JSONEncoder().encode(legacy), forKey: "timetable.lastSelection")
    let store = store()
    #expect(store.selection(for: semester(2026, .spring))?.timetableID == 11)
    #expect(store.selection(for: semester(2026, .autumn)) == nil)
  }

  @Test func clearForgetsEverySemester() {
    defer { UserDefaults().removePersistentDomain(forName: suite) }
    let store = store()
    let spring = semester(2026, .spring)
    store.save(semester: spring, timetableID: 11)
    store.save(semester: semester(2026, .autumn), timetableID: 22)
    store.clear()
    #expect(store.selection == nil)
    #expect(store.selection(for: spring) == nil)
  }
}
