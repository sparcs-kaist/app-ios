//
//  UserLocation.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Foundation

/// What is known of where the user is.
public enum UserLocation: Equatable, Sendable {
  /// Not known yet, or not any more.
  case locating
  /// The user doesn't let the app know, or this device doesn't.
  case denied
  /// The user lets the app know only the rough area, which is larger than campus.
  case imprecise
  case found(CampusRoute.Point)
}
