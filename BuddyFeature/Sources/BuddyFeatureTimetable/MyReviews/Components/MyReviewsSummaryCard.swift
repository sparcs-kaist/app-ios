//
//  MyReviewsSummaryCard.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

/// How many lectures the user has reviewed and the likes those got, like the GPA card.
struct MyReviewsSummaryCard: View {
  let reviews: MyReviews

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        SummaryValue(
          title: String(localized: "Reviewed", bundle: .module),
          value: "\(reviews.writtenCount)",
          total: "\(reviews.lectureCount)",
          alignment: .leading
        )
        Spacer()
        SummaryValue(
          title: String(localized: "Likes", bundle: .module),
          value: "\(reviews.likeCount)",
          total: nil,
          alignment: .trailing
        )
      }

      ProgressView(value: Double(reviews.writtenCount), total: Double(max(reviews.lectureCount, 1)))
        .progressViewStyle(ThickLinearProgressViewStyle(height: 18))
        .tint(reviews.writtenCount >= reviews.lectureCount ? .green : .accentColor)
        // The count above already says it.
        .accessibilityHidden(true)
    }
    .timetableCardStyle(isGlass: false)
  }
}
