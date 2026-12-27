//
//  LectureSearchList.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/10/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import TipKit

/// The lecture search results with the filter chips and search field beneath them. Shared by
/// the search sheet and the full-screen search, which differ only in what surrounds it.
struct LectureSearchList: View {
  @Bindable var viewModel: LectureSearchViewModel
  /// The timetable being added to, for spotting lectures that are already in it or overlap it.
  let timetable: Timetable?
  let selectedSemester: Semester
  var isSearchFocused: FocusState<Bool>.Binding
  let onOpenLecture: (Lecture) -> Void
  let onOpenCourse: (_ id: Int, _ name: String) -> Void
  let onAddLecture: AddLectureAction
  let onSelectDepartments: () -> Void
  let onChooseTimeOnTimetable: () -> Void
  /// An overlapping lecture waiting for the user to agree to replace what it overlaps.
  @State private var lectureToReplace: Lecture?
  /// Set in the full-screen search on a compact screen, whose timetable preview has a tip here.
  @Environment(\.lectureSearchTimetablePreview) private var preview
  /// Swiping, then peeking, above whichever results are showing.
  @State private var resultTips = TipGroup(.ordered) {
    SwipeToAddTip()
    PeekLectureTip()
  }

  var body: some View {
    List {
      if preview != nil {
        // A section of its own: as a row of the first section, it squares off that section's
        // top corners and draws a separator under itself.
        Section {
          TipView(TogglePreviewTip())
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
      }
      if !viewModel.hasCriteria {
        if viewModel.wishlist.isEmpty {
          ContentUnavailableView {
            Label(String(localized: "Search", bundle: .module), systemImage: "magnifyingglass")
          } description: {
            Text("Search courses, codes or professors, or browse with filters.", bundle: .module)
          }
        } else {
          // With nothing to search for yet, the lectures saved for this semester come first.
          results(
            for: viewModel.wishlist,
            showsRatings: false,
            wishlistHeader: String(localized: "Wishlist", bundle: .module)
          )
        }
      } else {
        switch viewModel.state {
        case .loading:
          skeleton
        case .error(let message):
          ContentUnavailableView {
            Label(String(localized: "Error", bundle: .module), systemImage: "exclamationmark.circle")
          } description: {
            Text(message)
          } actions: {
            Button(String(localized: "Retry", bundle: .module)) {
              viewModel.retry()
            }
          }
        case .loaded:
          if viewModel.courses.isEmpty {
            noResults
          } else {
            results(for: viewModel.courses)

            if viewModel.canLoadMore {
              ProgressView()
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .task(id: viewModel.loadedLectureCount) {
                  await viewModel.loadMore()
                }
            }
          }
        }
      }
    }
    // Soft edges let the results fade under the title and under the filter chips and search field.
    .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
    .contentWidth()
    .safeAreaBar(edge: .bottom) {
      VStack(spacing: 8) {
        CourseFilterBar(
          filter: $viewModel.filter,
          time: $viewModel.time,
          order: $viewModel.order,
          selectedDepartments: viewModel.selectedDepartments,
          onSelectDepartments: onSelectDepartments,
          onChooseTimeOnTimetable: onChooseTimeOnTimetable
        )
        LectureSearchField(text: $viewModel.searchKeyword, isFocused: isSearchFocused)
          .padding(.horizontal)
      }
      .padding(.bottom, isSearchFocused.wrappedValue ? 8 : 0)
      .contentWidth()
    }
    .scrollDismissesKeyboard(.immediately)
    .onAppear {
      viewModel.bind(selectedSemester: selectedSemester)
    }
    // The semester can change while the list stays on screen, such as after a refresh.
    .onChange(of: selectedSemester) {
      viewModel.bind(selectedSemester: selectedSemester)
    }
    .task {
      await viewModel.fetchDepartments()
    }
    .task(id: selectedSemester) {
      await viewModel.fetchWishlist(semester: selectedSemester)
    }
    .wishlistErrorAlert(viewModel)
    .lectureReplacementAlert(
      for: $lectureToReplace,
      conflicts: { timetable?.conflicts(with: $0) ?? [] },
      onReplace: { onAddLecture($0, true) }
    )
  }

  @ViewBuilder
  private func results(
    for courses: [CourseLecture],
    showsRatings: Bool = true,
    wishlistHeader: String? = nil
  ) -> some View {
    if let tip = resultTips.currentTip {
      TipView(tip)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
    LectureSearchResults(
      courses: courses,
      timetable: timetable,
      onOpenLecture: onOpenLecture,
      onOpenCourse: onOpenCourse,
      onAddLecture: { onAddLecture($0, false) },
      onReplaceLecture: { lectureToReplace = $0 },
      wishlistedLectureIDs: viewModel.wishlistedLectureIDs,
      onToggleWishlist: { lecture in Task { await viewModel.toggleWishlist(lecture) } },
      showsRatings: showsRatings,
      wishlistHeader: wishlistHeader
    )
  }

  /// The results' own shape with placeholder sections, so nothing jumps when the lectures arrive.
  private var skeleton: some View {
    LectureSearchResults(
      courses: Self.placeholderCourses,
      timetable: nil,
      onOpenLecture: { _ in },
      onOpenCourse: { _, _ in },
      onAddLecture: { _ in },
      onReplaceLecture: { _ in },
      wishlistedLectureIDs: [],
      onToggleWishlist: { _ in },
      // Grade letters are coloured, and would tint the skeleton.
      showsRatings: false
    )
    .redacted(reason: .placeholder)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  /// Courses of a few lengths, with one or two sections each, as real results tend to be.
  private static let placeholderCourses: [CourseLecture] = [
    ("Introduction to Programming", 2),
    ("Data Structures", 1),
    ("Probability and Statistics for Engineers", 2),
    ("Operating Systems", 1),
  ].enumerated().map { index, course in
    let template = Lecture.mock
    let courseID = -(index + 1)
    return CourseLecture(
      id: courseID,
      name: course.0,
      code: template.code,
      type: template.type,
      lectures: (0..<course.1).map { section in
        Lecture(
          id: courseID * 10 - section,
          courseID: courseID,
          section: template.section,
          name: course.0,
          subtitle: template.subtitle,
          code: template.code,
          department: template.department,
          type: template.type,
          capacity: template.capacity,
          enrolledCount: template.enrolledCount,
          credit: template.credit,
          creditAU: template.creditAU,
          grade: template.grade,
          load: template.load,
          speech: template.speech,
          isEnglish: template.isEnglish,
          professors: template.professors,
          classes: template.classes,
          exams: template.exams,
          classDuration: template.classDuration,
          expDuration: template.expDuration
        )
      },
      completed: false
    )
  }

  @ViewBuilder
  private var noResults: some View {
    if viewModel.filter.isEmpty && viewModel.time.isEmpty {
      ContentUnavailableView.search(text: viewModel.searchKeyword)
    } else {
      ContentUnavailableView {
        Label(String(localized: "No Results", bundle: .module), systemImage: "magnifyingglass")
      } description: {
        Text("Try a different keyword or remove some filters.", bundle: .module)
      }
    }
  }
}

extension View {
  /// Says why a wishlist change was undone. Lectures pushed over the results need it too, since an
  /// alert on a screen they cover does not appear.
  func wishlistErrorAlert(_ viewModel: LectureSearchViewModel) -> some View {
    alert(
      String(localized: "Couldn't Update Wishlist", bundle: .module),
      isPresented: Binding(get: { viewModel.wishlistError != nil }, set: { if !$0 { viewModel.wishlistError = nil } }),
      actions: { Button(String(localized: "Okay", bundle: .module), role: .close) { } },
      message: { Text(viewModel.wishlistError ?? "") }
    )
  }
}

extension EnvironmentValues {
  /// The timetable lecture search adds to, for the screens pushed from it.
  @Entry var lectureSearchTimetableName = ""
}

/// Builds the screens pushed from lecture search, the same way in each presentation.
struct LectureSearchDestination: View {
  let route: LectureSearchRoute
  let viewModel: LectureSearchViewModel
  let timetable: Timetable?
  let onAdd: AddLectureAction

  var body: some View {
    switch route {
    case .lecture(let lecture):
      LectureDetailView(
        lecture: lecture,
        onAdd: { onAdd(lecture, false) },
        onReplace: { onAdd(lecture, true) },
        conflicts: timetable?.conflicts(with: lecture) ?? [],
        isAdded: timetable?.contains(lecture) ?? false,
        isWishlisted: viewModel.isWishlisted(lecture),
        onToggleWishlist: { Task { await viewModel.toggleWishlist(lecture) } },
        lectureClass: lecture.classes.first
      )
    case .course(let id, let name):
      CourseView(courseID: id, name: name)
    }
  }
}
