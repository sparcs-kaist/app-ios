//
//  CampusMapCredits.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import SwiftUI
import BuddyDomain

/// Who made the map's data, over a corner of the map for its first moments.
///
/// OpenStreetMap asks for it to be seen without a tap, and lets it go after five seconds as long as it
/// can still be found: `CampusMapLicences.data` is listed in Settings.
struct CampusMapCredits: View {
  let style: CampusMapStyle

  @State private var isShown = true

  var body: some View {
    Text(verbatim: style.dataSources.map { "© \($0.name)" }.joined(separator: " "))
      .font(.caption2)
      .foregroundStyle(.secondary)
      .lineLimit(1)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(.regularMaterial, in: .capsule)
      .opacity(isShown ? 1 : 0)
      .accessibilityHidden(!isShown)
      .allowsHitTesting(false)
      // Again for another style, whose tiles can be someone else's.
      .task(id: style) {
        isShown = true
        guard (try? await Task.sleep(for: .seconds(5))) != nil else { return }
        withAnimation(.easeOut(duration: 0.6)) { isShown = false }
      }
  }
}

private extension CampusMapStyle {
  /// As each style's own file names them.
  var dataSources: [CampusMapLicences.DataSource] {
    [self == .simple ? .openMapTiles : .mapTiler, .openStreetMap]
  }
}
