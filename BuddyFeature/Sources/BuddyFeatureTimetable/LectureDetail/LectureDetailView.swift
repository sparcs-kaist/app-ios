//
//  LectureDetailView.swift
//  soap
//
//  Created by Soongyu Kwon on 26/06/2025.
//

import Foundation
import SwiftUI
import Factory
import BuddyDomain
import FirebaseAnalytics
import TipKit

struct LectureDetailView: View {
  let lecture: Lecture
  let onAdd: (() -> Void)?
  /// Adds the lecture in place of what it overlaps, once confirmed. Without it, an overlapping
  /// lecture only explains why it can't be added.
  let onReplace: (() -> Void)?
  /// Lectures and activities in the timetable whose times overlap this lecture.
  let conflicts: [String]
  /// Whether the timetable already holds this lecture.
  let isAdded: Bool
  let isWishlisted: Bool
  /// Shows a heart in the toolbar when set.
  let onToggleWishlist: (() -> Void)?
  let lectureClass: LectureClass?
  /// Shows a row for the syllabus when set.
  let syllabusURL: URL?

  init(
    lecture: Lecture,
    onAdd: (() -> Void)?,
    onReplace: (() -> Void)? = nil,
    conflicts: [String] = [],
    isAdded: Bool = false,
    isWishlisted: Bool = false,
    onToggleWishlist: (() -> Void)? = nil,
    lectureClass: LectureClass? = nil,
    syllabusURL: URL? = nil
  ) {
    self.lecture = lecture
    self.onAdd = onAdd
    self.onReplace = onReplace
    self.conflicts = conflicts
    self.isAdded = isAdded
    self.isWishlisted = isWishlisted
    self.onToggleWishlist = onToggleWishlist
    self.lectureClass = lectureClass
    self.syllabusURL = syllabusURL
  }

  private var isOverlapping: Bool { !conflicts.isEmpty }

  @Environment(\.dismiss) private var dismiss
  @Environment(\.isInLectureSearchInspector) private var isInInspector
  @Environment(\.lectureSearchTimetableName) private var timetableName
  @State private var viewModel = LectureDetailViewModel()
  @State private var showReviewComposeView: Bool = false
  /// Whether the review sheet's modifier is attached; see the `.background` below.
  @State private var isReviewSheetAttached: Bool = false
  /// The review the sheet edits; `nil` when it writes a new one.
  @State private var editingReview: LectureReview?

  @State private var showSyllabus: Bool = false
  /// As with the review sheet.
  @State private var isSyllabusSheetAttached: Bool = false

  @State private var showCannotAddLectureAlert: Bool = false
  @State private var showReplaceAlert: Bool = false
  /// Whether Friends and Reviews are on screen. They come in together, once it is known whether any
  /// friends share the lecture: Friends coming in later would push the reviews down.
  @State private var showsFriendsAndReviews = false
  /// Set when Friends has taken too long for Reviews to wait for it.
  @State private var hasWaitedForFriends = false

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 20) {
          // Not for an overlapping lecture, whose Add button first asks to replace what it overlaps,
          // nor in the inspector, whose Add button is in a bar of its own.
          if onAdd != nil && !isAdded && !isOverlapping && !isInInspector {
            TipView(AddFromDetailTip(timetableName: timetableName))
          }

          // Lecture Summary
          LectureSummary(lecture: lecture)

          if onAdd != nil && !isAdded && isOverlapping {
            conflictWarning
          }

          // Lecture Information
          LectureInformationSection(
            lecture: lecture,
            lectureClass: lectureClass,
            onOpenSyllabus: syllabusURL == nil ? nil : { presentSyllabus() },
            building: viewModel.building
          ) { row in
            withAnimation(.snappy) { proxy.scrollTo(row) }
          }

          if showsFriendsAndReviews {
            if let friends = viewModel.friends, !friends.isEmpty {
              LectureFriendsSection(friends: friends)
            }

            // Lecture Reviews
            LectureReviewsSection(
              gradeLetter: lecture.gradeLetter,
              loadLetter: lecture.loadLetter,
              speechLetter: lecture.speechLetter,
              state: viewModel.state,
              reviews: $viewModel.reviews,
              reviewDigest: viewModel.reviewDigest,
              reviewSummaries: viewModel.reviewSummaries,
              sectionSubtitles: viewModel.course?.sectionSubtitles ?? [:],
              ownReview: viewModel.ownReview(of: lecture),
              writtenReviewIDs: viewModel.writtenReviewIDs,
              canWriteReview: viewModel.canWriteReview(of: lecture),
              onWriteReview: { presentReviewCompose() },
              onEditReview: { presentReviewCompose(editing: $0) }
            )
          } else {
            ProgressView()
              .frame(maxWidth: .infinity, minHeight: 120)
          }
        }
        .padding([.horizontal, .bottom])
        .contentWidth()
      }
    }
    // Content fades under the navigation bar, and in lecture search under the timetable preview.
    .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
    .summarisesReviews(viewModel.reviews, with: viewModel.reviewDigest, isLoaded: viewModel.state == .loaded)
    .task {
      async let courseFetch = viewModel.fetchCourse(courseID: lecture.courseID)
      async let reviewsFetch = viewModel.fetchReviews(lecture: lecture)
      async let friendsFetch = viewModel.fetchFriends(lectureID: lecture.id)
      async let buildingFetch: Void = viewModel.fetchBuilding(of: lectureClass)

      await courseFetch
      await reviewsFetch
      await friendsFetch
      await buildingFetch
    }
    .task {
      try? await Task.sleep(for: .seconds(3))
      hasWaitedForFriends = true
    }
    // Once shown they stay, such as while the reviews load again after writing one.
    .onChange(of: viewModel.state != .loading && (viewModel.hasFetchedFriends || hasWaitedForFriends), initial: true) { _, isReady in
      if isReady { showsFriendsAndReviews = true }
    }
    .lectureScreenTitle(lecture.name)
    .toolbar {
      // At the bottom, within reach and with room for Add's label, leaving the top to the title and
      // the Timetable button. In lecture search's inspector, its navigation bar has these.
      if let onToggleWishlist, !isInInspector {
        ToolbarItem(placement: .bottomBar) {
          WishlistToolbarButton(isWishlisted: isWishlisted, action: onToggleWishlist)
            // The bar insets an item without its glass, leaving it further in than Add is.
            .padding(.leading, -5)
        }
        .sharedBackgroundVisibility(.hidden)
        .horizontalOnly()
      }
      if onAdd != nil, !isInInspector {
        ToolbarSpacer(.flexible, placement: .bottomBar)
          .horizontalOnly()
        // Kept horizontal where bars are vertical, which would show only its symbol.
        ToolbarItem(placement: .bottomBar) {
          addButton
        }
        .horizontalOnly()
      }
    }
    .alert(String(localized: "Cannot Add Lecture", bundle: .module), isPresented: $showCannotAddLectureAlert, actions: {
      Button(String(localized: "Okay", bundle: .module), role: .close) { }
    }, message: {
      Text("This lecture overlaps with \(conflictList) in your timetable.", bundle: .module)
    })
    .alert(LectureReplacement.title, isPresented: $showReplaceAlert) {
      Button(LectureReplacement.confirm, role: .destructive) {
        if !isInInspector {
          dismiss()
        }
        onReplace?()
      }
      Button(LectureReplacement.cancel, role: .cancel) { }
    } message: {
      Text(LectureReplacement.message(conflicts: conflicts))
    }
    .background {
      // Attached only while composing: this view usually sits inside a sheet, and while a
      // `.sheet` modifier is anywhere in its content SwiftUI ignores changes to that sheet's
      // height, such as lecture search shrinking it to preview a lecture.
      if isReviewSheetAttached {
        Color.clear
          .sheet(isPresented: $showReviewComposeView, onDismiss: { isReviewSheetAttached = false }) {
            ReviewComposeView(lectureID: lecture.id, lectureName: lecture.name, editing: editingReview) { [editingReview] in
              Task { await viewModel.reviewSaved(edited: editingReview, lecture: lecture) }
            }
              .presentationDragIndicator(.visible)
          }
      }
      if isSyllabusSheetAttached, let syllabusURL {
        Color.clear
          .sheet(isPresented: $showSyllabus, onDismiss: { isSyllabusSheetAttached = false }) {
            SyllabusView(lecture: lecture, url: syllabusURL)
              .dismissesOnDeepLink()
          }
      }
    }
    // In the full-screen lecture search, the timetable preview stays a tap away.
    .lectureSearchTimetablePreview()
    // Without `onAdd` it's a sheet's root; pushed in lecture search, dismissing would only go back.
    .dismissesOnDeepLink(isEnabled: onAdd == nil && !showReviewComposeView)
    .analyticsScreen(name: "Lecture Detail", class: String(describing: Self.self))
  }

  @ViewBuilder
  private var addButton: some View {
    if isAdded {
      Button { } label: {
        addLabel(Text("Added", bundle: .module), systemImage: "checkmark")
      }
      .disabled(true)
    } else {
      // Still tappable when it conflicts: it offers to replace what it overlaps, or says why it
      // cannot be added where replacing isn't offered.
      Button(role: isOverlapping ? .close : .confirm) {
        if isOverlapping {
          if onReplace != nil {
            showReplaceAlert = true
          } else {
            showCannotAddLectureAlert = true
          }
        } else {
          AddFromDetailTip(timetableName: timetableName).invalidate(reason: .actionPerformed)
          // In lecture search's inspector, adding closes it.
          if !isInInspector {
            dismiss()
          }
          onAdd?()
        }
      } label: {
        addLabel(addTitle, systemImage: "plus")
      }
      // Not for an overlapping lecture, whose first tap asks to replace what it overlaps.
    }
  }

  private static let addLabelMaxWidth: CGFloat = 200

  /// Names the timetable it adds to, as lecture search's title does.
  private var addTitle: Text {
    timetableName.isEmpty
      ? Text("Add to Timetable", bundle: .module)
      : Text("Add to \"\(timetableName)\"", bundle: .module)
  }

  /// A plain stack, since toolbars reduce a `Label` to its icon.
  private func addLabel(_ title: Text, systemImage: String) -> some View {
    HStack(spacing: 6) {
      Image(systemName: systemImage)
        .accessibilityHidden(true)
      // A long name is cut in the middle, keeping what the button does in view.
      title
        .lineLimit(1)
        .truncationMode(.middle)
    }
    // A bar gives its items all the width they ask for, so without a limit a long name runs over
    // the heart and off the screen. This leaves room for both on the narrowest iPhones.
    .frame(maxWidth: Self.addLabelMaxWidth)
    .padding(.horizontal, 4)
  }

  /// Attaches the review sheet, then presents it on the next update. A sheet presented in the
  /// same update that attaches its modifier appears without animation.
  private func presentReviewCompose(editing review: LectureReview? = nil) {
    editingReview = review
    isReviewSheetAttached = true
    Task { @MainActor in
      showReviewComposeView = true
    }
  }

  /// Attached first, then presented, as the review sheet is.
  private func presentSyllabus() {
    viewModel.syllabusOpened()
    isSyllabusSheetAttached = true
    Task { @MainActor in
      showSyllabus = true
    }
  }

  private var conflictList: String {
    conflicts.formatted(.list(type: .and))
  }

  private var conflictWarning: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
      Text("Overlaps with \(conflictList)", bundle: .module)
        .multilineTextAlignment(.leading)
      Spacer(minLength: 0)
    }
    .font(.subheadline.weight(.medium))
    .foregroundStyle(.orange)
    .padding(12)
    .background(.orange.opacity(0.12), in: .rect(cornerRadius: 14))
    .accessibilityElement(children: .combine)
  }

}

//#Preview {
//  LectureDetailView(lecture: Lecture.mock, onAdd: nil, isOverlapping: false)
//}
