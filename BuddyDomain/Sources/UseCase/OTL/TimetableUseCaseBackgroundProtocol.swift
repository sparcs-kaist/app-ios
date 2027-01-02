//
//  TimetableUseCaseBackgroundProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 09/10/2025.
//

import Foundation

/// Each falls back to the cache when offline. A timetable is nil when it couldn't be loaded and
/// isn't cached either, which is not the same as having no classes.
public protocol TimetableUseCaseBackgroundProtocol: Sendable {
  func getCurrentMyTable() async -> Timetable?
  /// My Table for any semester.
  func getMyTable(year: Int, semester: SemesterType) async -> Timetable?
	func getTable(timetableID: Int) async -> Timetable?
	func getTableList() async -> [SemesterWithTimetables]
	func getCurrentSemester() async -> Semester?
}
