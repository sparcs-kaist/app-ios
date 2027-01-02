//
//  MapSheetHeader.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import SwiftUI

/// The top of a sheet over the map: a close button, and the title in the middle. Laid out like a
/// place's header, so the close button stays put from one sheet to the next.
struct MapSheetHeader: View {
  let title: Text
  let onClose: () -> Void

  private static let buttonSize: CGFloat = 44

  var body: some View {
    HStack(spacing: 12) {
      Button(role: .close, action: onClose) {
        Image(systemName: "xmark")
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(.primary)
          .frame(width: Self.buttonSize, height: Self.buttonSize)
          .glassEffect(.regular.interactive(), in: .circle)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Close", bundle: .module))

      title
        .font(.title2.weight(.bold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(.isHeader)

      // As wide as the button, to keep the title in the middle.
      Color.clear
        .frame(width: Self.buttonSize, height: Self.buttonSize)
        .accessibilityHidden(true)
    }
    .padding(.horizontal)
    // Clear of the grabber, which is right above the title.
    .padding(.top, 20)
    .padding(.bottom, 12)
  }
}
