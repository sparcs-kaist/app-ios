//
//  CampusPinStore.swift
//  BuddyDomain
//
//  Created by 하정우 on 11/29/26.
//

import Foundation

/// Saves the places pinned on the Campus map on this device, in the order they were pinned.
///
/// Stores `CampusPlace.id`: a campus map code such as `N11` where the place has one, otherwise the
/// backend's location ID. A pin whose place is gone from the map is kept but not shown.
public struct CampusPinStore {
  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

  static let key = "campusMap.pinnedPlaceIDs"

  public func pinnedPlaceIDs() -> [String] {
    defaults.stringArray(forKey: Self.key) ?? []
  }

  public func save(_ pinnedPlaceIDs: [String]) {
    defaults.set(pinnedPlaceIDs, forKey: Self.key)
  }
}
