//
//  NotificationsViewState.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation

public enum NotificationsViewState: Equatable {
  case loading
  case loaded
  case error(message: String)
}
