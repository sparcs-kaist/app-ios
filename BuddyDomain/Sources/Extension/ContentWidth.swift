//
//  ContentWidth.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/07/2026.
//

import SwiftUI

/// Shared layout metrics so scrollable content reads as a single, comfortable
/// column instead of stretching edge-to-edge in landscape or on iPad.
public enum ContentLayout {
  /// Maximum width of a content column. On narrow screens (iPhone portrait) the
  /// content still fills the available width; on wider screens (landscape, iPad,
  /// split view) it caps here and centres.
  public static let maxContentWidth: CGFloat = 600
}

public extension View {
  /// Constrains content to `ContentLayout.maxContentWidth` and centres it within
  /// the available space. The inner frame caps the width while the outer frame
  /// expands to full width so the capped column sits in the middle.
  func contentWidth() -> some View {
    self
      .frame(maxWidth: ContentLayout.maxContentWidth)
      .frame(maxWidth: .infinity)
  }

  /// `contentWidth()` for a scroll view or list. The scroll view keeps its full width, so its
  /// indicator sits at the screen's edge and a swipe anywhere scrolls it, while its content is
  /// inset to the same centred column.
  ///
  /// - Parameter indicatorsAtScreenEdge: Also moves the scroll bar past the trailing safe area,
  ///   to the screen's edge, instead of beside a sidebar such as iPhone Duo's vertical bar.
  func scrollContentWidth(isEnabled: Bool = true, indicatorsAtScreenEdge: Bool = false) -> some View {
    modifier(ScrollContentWidth(isEnabled: isEnabled, indicatorsAtScreenEdge: indicatorsAtScreenEdge))
  }
}

private struct ScrollContentWidth: ViewModifier {
  let isEnabled: Bool
  var indicatorsAtScreenEdge = false
  @State private var width: CGFloat = 0
  @State private var trailingSafeArea: CGFloat = 0

  private var margin: CGFloat {
    isEnabled ? max(0, (width - ContentLayout.maxContentWidth) / 2) : 0
  }

  func body(content: Content) -> some View {
    content
      .safeAreaPadding(.horizontal, margin)
      .contentMargins(.trailing, -margin - (indicatorsAtScreenEdge ? trailingSafeArea : 0), for: .scrollIndicators)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.trailing } action: { trailingSafeArea = $0 }
  }
}
