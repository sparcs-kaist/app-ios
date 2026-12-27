//
//  DismissesOnDeepLink.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

public extension View {
  /// Closes this sheet or cover when a link or notification opens something, which would otherwise
  /// open underneath it. Leave it off screens that hold a draft.
  func dismissesOnDeepLink(isEnabled: Bool = true) -> some View {
    modifier(DismissesOnDeepLink(isEnabled: isEnabled))
  }
}

private struct DismissesOnDeepLink: ViewModifier {
  let isEnabled: Bool
  @Environment(\.dismiss) private var dismiss

  func body(content: Content) -> some View {
    content
      .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { _ in
        if isEnabled { dismiss() }
      }
  }
}
