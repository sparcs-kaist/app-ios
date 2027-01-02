//
//  MyReviewsView.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import FirebaseAnalytics
import TimetableUI

/// Every lecture the user has taken, by semester, to write a review of or edit the one written.
public struct MyReviewsView: View {
  private struct Composition: Identifiable {
    let lecture: OTLTakenLecture
    /// The review to edit; `nil` to write one.
    let review: LectureReview?

    var id: Int { lecture.id }
  }

  @State private var viewModel: MyReviewsViewModelProtocol
  @State private var filter: MyReviews.Filter = .all
  @State private var composition: Composition?

  public init() {
    self.init(MyReviewsViewModel())
  }

  init(_ viewModel: MyReviewsViewModelProtocol) {
    self._viewModel = State(initialValue: viewModel)
  }

  public var body: some View {
    Group {
      switch viewModel.state {
      case .loading:
        list(.placeholder)
          .redacted(reason: .placeholder)
          .disabled(true)
      case let .loaded(reviews):
        if reviews.semesters.isEmpty {
          ContentUnavailableView(
            String(localized: "No Lectures Yet", bundle: .module),
            systemImage: "text.book.closed",
            description: Text("Lectures you’ve taken appear here for you to review.", bundle: .module)
          )
        } else {
          list(reviews)
            .refreshable { await viewModel.refresh() }
        }
      case let .error(message):
        ContentUnavailableView {
          Label(String(localized: "Couldn’t Load Your Reviews", bundle: .module), systemImage: "exclamationmark.triangle")
        } description: {
          Text(message)
        } actions: {
          Button(String(localized: "Try Again", bundle: .module)) {
            Task { await viewModel.load() }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    // Same backdrop as the Timetable screen, so the cards stand out.
    .background(Color.systemGroupedBackground)
    .timetableThemeFromSettings()
    .navigationTitle(String(localized: "My Reviews", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .task { await viewModel.load() }
    .sheet(item: $composition) { composition in
      ReviewComposeView(
        lectureID: composition.lecture.lectureID,
        lectureName: composition.lecture.name,
        editing: composition.review
      ) {
        Task { await viewModel.reviewSaved() }
      }
      .presentationDragIndicator(.visible)
    }
    .analyticsScreen(name: "My Reviews", class: String(describing: Self.self))
  }

  private func list(_ reviews: MyReviews) -> some View {
    let semesters = reviews.semesters(matching: filter)
    return ScrollView {
      LazyVStack(spacing: 20) {
        MyReviewsSummaryCard(reviews: reviews)
        filterBar(reviews)

        ForEach(semesters) { semester in
          MyReviewsSemesterCard(semester: semester) { lecture, review in
            composition = Composition(lecture: lecture, review: review)
          }
        }

        if semesters.isEmpty {
          // Only the filter can leave none.
          ContentUnavailableView(
            filter == .written
              ? String(localized: "No Reviews Yet", bundle: .module)
              : String(localized: "All Reviewed", bundle: .module),
            systemImage: filter == .written ? "square.and.pencil" : "checkmark.circle"
          )
          .padding(.top, 40)
        }
      }
      .padding()
      .contentWidth()
      .animation(.snappy, value: filter)
    }
    .scrollEdgeEffectStyle(.soft, for: .top)
  }

  private func filterBar(_ reviews: MyReviews) -> some View {
    ScrollView(.horizontal) {
      FilterChipRow {
        chip(String(localized: "All", bundle: .module), count: reviews.lectureCount, .all)
        chip(String(localized: "Not Written", bundle: .module), count: reviews.lectureCount - reviews.writtenCount, .notWritten)
        chip(String(localized: "Written", bundle: .module), count: reviews.writtenCount, .written)
      }
    }
    .scrollIndicators(.hidden)
    // So the chips' glass and shadows aren't cut off at the column's edges.
    .scrollClipDisabled()
    .sensoryFeedback(.selection, trigger: filter)
  }

  private func chip(_ title: String, count: Int, _ value: MyReviews.Filter) -> some View {
    FilterChip("\(title) \(count)", isSelected: filter == value) { filter = value }
  }
}

private extension MyReviews {
  /// Stand-in lectures for the skeleton shown while loading.
  static let placeholder = MyReviews(
    history: OTLUserLectureHistory(
      semesters: [(2026, SemesterType.autumn, 2), (2026, .spring, 5)].map { year, type, count in
        OTLUserLectureSemester(year: year, semesterType: type, lectures: (0..<count).map { index in
          OTLTakenLecture(
            courseID: index,
            lectureID: year * 100 + type.intValue * 10 + index,
            name: index.isMultiple(of: 2) ? "Introduction to Algorithms" : "Data Structures",
            code: "CS.20006",
            professors: [Professor(id: 1, name: "Professor")],
            hasWrittenReview: false
          )
        })
      },
      totalLecturesCount: 7,
      reviewedLecturesCount: 0,
      totalLikesCount: 0
    ),
    reviews: [],
    semesters: []
  )
}
