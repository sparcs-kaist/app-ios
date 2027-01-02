//
//  MyReviewsSemesterCard.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

/// A semester's lectures, each with the user's review or a button to write one. Laid out like the
/// Timetable screen's lecture list.
struct MyReviewsSemesterCard: View {
  let semester: MyReviews.Semester
  let onSelect: (OTLTakenLecture, LectureReview?) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(semester.title)
        .font(.title3)
        .fontWeight(.bold)
        .accessibilityAddTraits(.isHeader)

      ForEach(semester.lectures) { item in
        row(item)

        if item.id != semester.lectures.last?.id {
          Divider()
            .padding(.leading, 20)
        }
      }
    }
    .timetableCardStyle(isGlass: false)
  }

  @ViewBuilder
  private func row(_ item: MyReviews.Item) -> some View {
    switch item.status {
    case let .written(review) where !review.isDeleted:
      button(item, editing: review)
        .accessibilityHint(Text("Edit Review", bundle: .module))
    case .notWritten:
      button(item, editing: nil)
        .accessibilityHint(Text("Write a Review", bundle: .module))
    default:
      MyReviewRow(item: item)
        .accessibilityElement(children: .combine)
    }
  }

  private func button(_ item: MyReviews.Item, editing review: LectureReview?) -> some View {
    Button {
      onSelect(item.lecture, review)
    } label: {
      MyReviewRow(item: item)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}
