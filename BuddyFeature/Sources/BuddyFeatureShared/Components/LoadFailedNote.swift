//
//  LoadFailedNote.swift
//  BuddyFeature
//

import SwiftUI

/// `LoadFailedView` for one part of a screen, such as a summary in a card or the end of a list.
public struct LoadFailedNote: View {
  private let message: String
  private let alignment: HorizontalAlignment
  private let retry: @MainActor () async -> Void

  public init(
    _ message: String,
    alignment: HorizontalAlignment = .leading,
    retry: @escaping @MainActor () async -> Void
  ) {
    self.message = message
    self.alignment = alignment
    self.retry = retry
  }

  public var body: some View {
    VStack(alignment: alignment, spacing: 8) {
      Label(message, systemImage: "exclamationmark.triangle")
        .foregroundStyle(.secondary)
      Button(String(localized: "Try Again", bundle: .module), systemImage: "arrow.clockwise") {
        Task { await retry() }
      }
      .buttonStyle(.glass)
    }
    .font(.footnote)
  }
}

#Preview {
  LoadFailedNote("Unable to summarise this post.") { }
}
