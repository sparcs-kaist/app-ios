//
//  LectureClass+CampusPlace.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation

extension LectureClass {
  /// The building's code on the campus map, such as "E11". Nil for classes held online or off the map.
  ///
  /// `buildingCode` alone won't do: in older semesters it is the registrar's own number, "304", and
  /// only the name, "(E11)창의학습관", has the code on the building.
  public var campusCode: String? {
    if let match = buildingName.prefixMatch(of: /\s*\(\s*([A-Z]\d+(?:-\d+)?)\s*\)/) {
      return String(match.1)
    }
    let trimmed = buildingCode.trimmingCharacters(in: .whitespaces)
    return trimmed.wholeMatch(of: /[A-Z]\d+(?:-\d+)?/) == nil ? nil : trimmed
  }

  /// The building the class is in, if it is among `places`.
  public func building(in places: [CampusPlace]) -> CampusPlace? {
    guard let campusCode else { return nil }
    // Shuttle stops have codes too, "O1".
    return places.first { $0.code == campusCode && $0.category != .olevStop }
  }
}
