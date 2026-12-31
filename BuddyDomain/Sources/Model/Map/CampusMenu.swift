//
//  CampusMenu.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import Foundation

public enum MealKind: String, CaseIterable, Identifiable, Hashable, Sendable {
  case breakfast
  case lunch
  case dinner

  public var id: String { rawValue }
}

/// A day's menu at a campus cafeteria (학식), split into meals and then courses (코너).
public struct CafeteriaMenu: Hashable, Sendable {
  public let placeID: String
  public let date: Date
  public let meals: [CafeteriaMeal]

  public init(placeID: String, date: Date, meals: [CafeteriaMeal]) {
    self.placeID = placeID
    self.date = date
    self.meals = meals
  }

  public func meal(_ kind: MealKind) -> CafeteriaMeal? {
    meals.first { $0.kind == kind }
  }

  /// Open while a meal is served and closed in between; a meal with nothing on doesn't count. Nil
  /// when no meal says its hours. Goes by campus time wherever the device is.
  public func status(at date: Date, calendar: Calendar = .kaist) -> OpeningStatus? {
    guard meals.contains(where: { $0.serving != nil }) else { return nil }
    let servings = meals.filter { !$0.courses.isEmpty }.compactMap(\.serving)
    let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    return OpeningStatus(at: minute, in: servings) ?? .closed(opens: nil, dayOffset: 0)
  }
}

public struct CafeteriaMeal: Identifiable, Hashable, Sendable {
  public var id: MealKind { kind }
  public let kind: MealKind
  public let serving: OpeningHours.Interval?
  public let courses: [CafeteriaCourse]
  /// What the cafeteria says about the meal, such as a change of hours.
  public let notes: [String]

  public init(kind: MealKind, serving: OpeningHours.Interval?, courses: [CafeteriaCourse], notes: [String] = []) {
    self.kind = kind
    self.serving = serving
    self.courses = courses
    self.notes = notes
  }
}

public struct CafeteriaCourse: Identifiable, Hashable, Sendable {
  public let id: String
  /// The corner serving it; nil when the cafeteria has only one.
  public let name: String?
  public let dishes: [String]
  /// Price in won.
  public let price: Int?
  public let calories: Int?
  public let isSoldOut: Bool

  public init(
    id: String,
    name: String?,
    dishes: [String],
    price: Int?,
    calories: Int? = nil,
    isSoldOut: Bool = false
  ) {
    self.id = id
    self.name = name
    self.dishes = dishes
    self.price = price
    self.calories = calories
    self.isSoldOut = isSoldOut
  }
}

/// A restaurant's standing menu.
public struct RestaurantMenu: Hashable, Sendable {
  public let placeID: String
  public let sections: [RestaurantMenuSection]

  public init(placeID: String, sections: [RestaurantMenuSection]) {
    self.placeID = placeID
    self.sections = sections
  }

  public var popularItems: [RestaurantMenuItem] {
    sections.flatMap(\.items).filter(\.isPopular)
  }
}

public struct RestaurantMenuSection: Identifiable, Hashable, Sendable {
  public let id: String
  public let title: String
  public let items: [RestaurantMenuItem]

  public init(id: String, title: String, items: [RestaurantMenuItem]) {
    self.id = id
    self.title = title
    self.items = items
  }
}

public struct RestaurantMenuItem: Identifiable, Hashable, Sendable {
  public let id: String
  public let name: String
  public let detail: String?
  /// Price in won.
  public let price: Int
  public let isPopular: Bool

  public init(id: String, name: String, detail: String? = nil, price: Int, isPopular: Bool = false) {
    self.id = id
    self.name = name
    self.detail = detail
    self.price = price
    self.isPopular = isPopular
  }
}
