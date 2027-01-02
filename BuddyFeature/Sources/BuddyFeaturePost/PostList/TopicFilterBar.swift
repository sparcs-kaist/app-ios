//
//  TopicFilterBar.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 24/10/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// A board's topics as a row of chips, "All" first, narrowing the list to one of them.
struct TopicFilterBar: View {
  let topics: [AraBoardTopic]
  @Binding var selection: AraBoardTopic?
  /// Whether the posts below are a capped column, which the chips then start in line with. The
  /// Market grid uses the whole width, and its chips start at the edge as its photos do.
  var isAboveColumn = true

  var body: some View {
    ScrollView(.horizontal) {
      FilterChipRow {
        FilterChip(String(localized: "All", bundle: .module), isSelected: selection == nil) {
          selection = nil
        }
        ForEach(topics) { topic in
          FilterChip(topic.name.localized(), isSelected: selection == topic) {
            selection = topic
          }
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 6)
    }
    .scrollIndicators(.hidden)
    // The chips start where the posts below do, and still scroll out to the screen's edges.
    .scrollContentWidth(isEnabled: isAboveColumn)
    .sensoryFeedback(.selection, trigger: selection)
  }
}
