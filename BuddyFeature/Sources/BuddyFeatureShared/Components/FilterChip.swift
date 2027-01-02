//
//  FilterChip.swift
//  BuddyFeature
//

import SwiftUI

/// One choice in a `FilterChipRow` that narrows the list below to it.
public struct FilterChip: View {
  private let title: String
  private let isSelected: Bool
  private let action: () -> Void

  public init(_ title: String, isSelected: Bool, action: @escaping () -> Void) {
    self.title = title
    self.isSelected = isSelected
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      Text(title)
        .font(.subheadline.weight(isSelected ? .semibold : .regular))
        .foregroundStyle(isSelected ? Color.white : .primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        // Tinted rather than filled, so the selected chip is the same glass as the others.
        .glassEffect(.regular.tint(isSelected ? Color.accentColor : nil).interactive(), in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    // The whole chip: in a glass container, only its text would count.
    .contentShape([.interaction, .accessibility], .capsule)
    .animation(.snappy, value: isSelected)
  }
}
