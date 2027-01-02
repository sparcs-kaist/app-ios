//
//  LoadFailedView.swift
//  BuddyFeature
//

import SwiftUI

/// Takes the place of a screen's content when it couldn't be fetched, with a button to try again.
public struct LoadFailedView: View {
  private let title: String
  private let message: String
  private let retry: @MainActor () async -> Void

  public init(_ title: String, message: String, retry: @escaping @MainActor () async -> Void) {
    self.title = title
    self.message = message
    self.retry = retry
  }

  public var body: some View {
    ContentUnavailableView {
      Label(title, systemImage: "exclamationmark.triangle")
    } description: {
      Text(message)
    } actions: {
      Button(String(localized: "Try Again", bundle: .module)) {
        Task { await retry() }
      }
    }
  }
}

#Preview {
  LoadFailedView("Unable to Load Feed", message: "No internet connection.") { }
}
