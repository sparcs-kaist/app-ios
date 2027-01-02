//
//  FilterChipRow.swift
//  BuddyFeature
//

import SwiftUI

/// `FilterChip`s side by side in one glass container, so a chip that swells under a finger flows
/// into the ones beside it.
public struct FilterChipRow<Content: View>: View {
  private static var spacing: CGFloat { 8 }

  @Environment(\.isEnabled) private var isEnabled

  private let content: Content

  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  public var body: some View {
    // No wider than the gaps, so the chips stay apart until one is touched.
    GlassEffectContainer(spacing: Self.spacing) {
      HStack(spacing: Self.spacing) {
        content
      }
      .disabled(!isEnabled)
    }
    // Disabled glass loses its tint, so the chip just chosen would flash grey while the list it
    // filters reloads. Only the container, which draws the glass, is kept enabled.
    .environment(\.isEnabled, true)
  }
}
