//
//  AlertState.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/02/2026.
//

import SwiftUI

public struct AlertState: Identifiable {
  public let id = UUID()
  public let title: String
  public let message: String
  /// Runs what failed again, for an alert that offers to.
  public let retry: (@MainActor () async -> Void)?

  public init(title: String, message: String, retry: (@MainActor () async -> Void)? = nil) {
    self.title = title
    self.message = message
    self.retry = retry
  }
}

