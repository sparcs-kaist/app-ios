//
//  SearchField.swift
//  BuddyFeatureSearch
//
//  Created by Hyunwoo Choe on 03/01/2027.
//

import SwiftUI

/// Looks and works like the system's search field, which can't be focused until the screen it is on has
/// finished sliding in, and then takes another half a second. This one can be right away, so the keyboard
/// comes up along with the screen.
struct SearchField: View {
  @Binding var text: String
  var isFocused: FocusState<Bool>.Binding

  private static let height: CGFloat = 48

  var body: some View {
    GlassEffectContainer(spacing: 10) {
      HStack(spacing: 10) {
        field

        if isFocused.wrappedValue {
          Button {
            text = ""
            isFocused.wrappedValue = false
          } label: {
            Image(systemName: "xmark")
              .font(.system(size: 17, weight: .medium))
              .frame(width: Self.height, height: Self.height)
              .contentShape(.circle)
          }
          .buttonStyle(.plain)
          .glassEffect(.regular.interactive(), in: .circle)
          .accessibilityLabel(Text("Close", bundle: .module))
        }
      }
    }
    .animation(.snappy, value: isFocused.wrappedValue)
  }

  private var field: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .font(.body.weight(.medium))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)

      TextField(text: $text, prompt: Text("Search", bundle: .module)) {
        Text("Search", bundle: .module)
      }
      .focused(isFocused)
      .submitLabel(.search)
      .autocorrectionDisabled()
      .accessibilityAddTraits(.isSearchField)

      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Clear", bundle: .module))
      }
    }
    .padding(.horizontal, 14)
    .frame(height: Self.height)
    .contentShape(.capsule)
    .onTapGesture { isFocused.wrappedValue = true }
    .glassEffect(.regular.interactive(), in: .capsule)
  }
}
