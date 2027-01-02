//
//  MyReviewRow.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain
import TimetableUI

/// A lecture the user took, in its timetable colour, with their review of it beneath.
struct MyReviewRow: View {
  let item: MyReviews.Item
  @Environment(\.timetableTheme) private var theme

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Circle()
          .fill(theme.color(forCourseID: item.lecture.courseID))
          .frame(width: 12, height: 12)

        VStack(alignment: .leading) {
          Text(item.lecture.name)
            .font(.headline)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
          HStack {
            caption(item.lecture.code, systemImage: "text.book.closed")
            if let professor = item.lecture.professors.first?.name, !professor.isEmpty {
              caption(professor, systemImage: "person")
            }
          }
          .font(.caption)
          .foregroundStyle(.secondary)
        }

        Spacer()

        action
      }

      if case let .written(review) = item.status, !review.isDeleted {
        content(of: review)
          // In line with the name, past the dot.
          .padding(.leading, 20)
      }
    }
  }

  /// Like grade entry's buttons: orange for what's left to do.
  @ViewBuilder
  private var action: some View {
    switch item.status {
    case let .written(review):
      if review.isDeleted {
        note(String(localized: "Removed by moderators", bundle: .module))
      } else {
        capsule(String(localized: "Edit (Review)", defaultValue: "Edit", bundle: .module), color: .accentColor)
      }
    case .notWritten:
      capsule(String(localized: "Write", bundle: .module), color: .orange)
    case .notOpen:
      note(String(localized: "Opens after the drop deadline", bundle: .module))
    case .unavailable:
      note(String(localized: "Reviewed", bundle: .module))
    }
  }

  private func content(of review: LectureReview) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(review.content)
        .font(.subheadline)
        .lineLimit(3)
        .multilineTextAlignment(.leading)

      HStack(spacing: 10) {
        rating(String(localized: "Grade", bundle: .module), review.grade)
        rating(String(localized: "Load", bundle: .module), review.load)
        rating(String(localized: "Speech", bundle: .module), review.speech)
        Spacer(minLength: 0)
        if review.like > 0 {
          HStack(spacing: 4) {
            Text("\(review.like)")
              .fontDesign(.rounded)
              .fontWeight(.semibold)
            Image(systemName: "arrowshape.up")
          }
          .foregroundStyle(.secondary)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text("\(review.like) likes", bundle: .module))
        }
      }
      .font(.footnote)
    }
  }

  private func caption(_ text: String, systemImage: String) -> some View {
    HStack(spacing: 4) {
      Image(systemName: systemImage)
        .accessibilityHidden(true)
      Text(text)
        .lineLimit(1)
    }
  }

  private func capsule(_ title: String, color: Color) -> some View {
    Text(title)
      .font(.subheadline)
      .fontWeight(.semibold)
      .padding(.horizontal, 12)
      .padding(.vertical, 7)
      .foregroundStyle(color)
      .background(color.opacity(0.15), in: .capsule)
      .fixedSize()
  }

  private func note(_ text: String) -> some View {
    Text(text)
      .font(.caption)
      .foregroundStyle(.secondary)
      .multilineTextAlignment(.trailing)
      .frame(maxWidth: 110, alignment: .trailing)
  }

  private func rating(_ title: String, _ letter: String) -> some View {
    HStack(spacing: 4) {
      Text(title)
        .foregroundStyle(.tertiary)
        .fontWeight(.medium)
        .textCase(.uppercase)
      Text(letter)
        .foregroundStyle(.secondary)
        .fontDesign(.rounded)
        .fontWeight(.semibold)
    }
    .accessibilityElement(children: .combine)
  }
}
