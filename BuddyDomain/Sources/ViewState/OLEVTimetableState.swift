//
//  OLEVTimetableState.swift
//  BuddyDomain
//
//  Created by Hyunwoo Choe on 03/01/2027.
//

import Foundation

/// Tells a timetable that isn't here from one without any buses.
public enum OLEVTimetableState: Equatable, Sendable {
  case loading
  case loaded
  case failed
}
