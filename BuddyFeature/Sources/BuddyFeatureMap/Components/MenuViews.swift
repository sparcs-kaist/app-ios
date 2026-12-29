//
//  MenuViews.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import BuddyDomain

/// A restaurant's menu: popular dishes first, then every section.
struct RestaurantMenuView: View {
  let menu: RestaurantMenu
  @State private var isExpanded = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(isExpanded ? menu.sections : [collapsedSection]) { section in
        VStack(alignment: .leading, spacing: 8) {
          if !section.title.isEmpty {
            Text(section.title)
              .font(.footnote.weight(.semibold))
              .foregroundStyle(.secondary)
              .textCase(.uppercase)
          }
          ForEach(section.items) { item in
            RestaurantMenuItemRow(item: item, showsBadge: isExpanded)
          }
        }
      }

      if collapsedSection.items.count < menu.sections.flatMap(\.items).count {
        Button {
          withAnimation(.snappy) { isExpanded.toggle() }
        } label: {
          Text(isExpanded ? String(localized: "Show Less", bundle: .module) : String(localized: "Full Menu", bundle: .module))
            .font(.subheadline.weight(.semibold))
        }
      }
    }
  }

  /// The popular dishes, or the first few where the menu doesn't say which those are.
  private var collapsedSection: RestaurantMenuSection {
    let popular = menu.popularItems
    return RestaurantMenuSection(
      id: "popular",
      title: popular.isEmpty ? "" : String(localized: "Popular", bundle: .module),
      items: popular.isEmpty ? Array(menu.sections.flatMap(\.items).prefix(3)) : popular
    )
  }
}

struct RestaurantMenuItemRow: View {
  let item: RestaurantMenuItem
  var showsBadge: Bool = true

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 4) {
          Text(item.name)
            .font(.subheadline.weight(.medium))
          if showsBadge && item.isPopular {
            Image(systemName: "star.fill")
              .font(.caption2)
              .foregroundStyle(.orange)
              .accessibilityLabel(Text("Popular", bundle: .module))
          }
        }
        if let detail = item.detail {
          Text(detail)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      Spacer()
      Text(item.price.wonText)
        .font(.subheadline.monospacedDigit())
    }
  }
}
