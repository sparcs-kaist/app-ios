//
//  CafeteriaDay.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Foundation

/// A day at a cafeteria, and what is known of its menu.
public struct CafeteriaDay: Identifiable, Hashable, Sendable {
  public enum Menu: Hashable, Sendable {
    case loading
    case failed
    /// Nil when nothing is up for the day: closed, or not posted yet. The server doesn't say which.
    case loaded(CafeteriaMenu?)
  }

  public var id: Date { date }
  /// The start of the day on campus.
  public let date: Date
  public let menu: Menu

  public init(date: Date, menu: Menu) {
    self.date = date
    self.menu = menu
  }

  /// Known to serve nothing. There can still be a note that says why.
  public var isEmpty: Bool {
    guard case .loaded(let menu) = menu else { return false }
    return menu?.meals.allSatisfy(\.courses.isEmpty) ?? true
  }

  /// The days menus are posted for: the one `date` is in and the six after it.
  public static func week(from date: Date) -> [Date] {
    let calendar = Calendar.kaist
    let start = calendar.startOfDay(for: date)
    return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
  }
}
