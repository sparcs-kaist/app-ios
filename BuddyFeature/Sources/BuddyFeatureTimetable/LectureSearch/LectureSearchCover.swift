//
//  LectureSearchCover.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// The full-screen lecture search, pushed over the tab bar on a navigation stack of its own.
struct LectureSearchCover: View {
  let session: LectureSearchSession
  let timetableDisplayName: String
  let selectedSemester: Semester

  /// The search, then the lectures, courses and pickers pushed from it.
  @State private var path = NavigationPath()
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass

  var body: some View {
    GeometryReader { reader in
      PushOverTabBarStack(path: $path, backTitle: Text("Timetable", bundle: .module)) {
        LectureSearchPage(
          session: session,
          timetableDisplayName: timetableDisplayName,
          selectedSemester: selectedSemester,
          containerSize: reader.size,
          path: $path
        )
      }
      // Over the stack rather than on its screens, so the timetable preview is one view that stays
      // in place as screens are pushed and popped.
      .overlay(alignment: .top) {
        LectureSearchPreviewOverlay(preview: session.preview)
      }
      // On the stack rather than its root, so errors show over every screen of the search, such as
      // a lecture that could not be added.
      .timetableErrorAlert(session.timetableViewModel)
      .onChange(of: verticalSizeClass) {
        // Turned or closed to a screen too short for it, the preview makes way for the results, as
        // it does when the search opens on one. Observed here rather than in the search, which may
        // be covered by a lecture pushed on top of it.
        if verticalSizeClass == .compact {
          withAnimation(LectureSearchTimetablePreview.animation) {
            session.preview.isExpanded = false
          }
        }
      }
      .onChange(of: isWide(reader.size), initial: true) { _, isWide in
        // Decided before the search sees the new width, so the inspector's screens are already
        // in the stack, or back in the inspector, when it lays out for it. Here rather than in
        // the search, which may be covered by a lecture pushed on top of it.
        if isWide {
          moveStackToInspector()
        } else {
          moveInspectorToStack()
        }
        session.isWide = isWide
      }
      .onChange(of: path.count) { _, count in
        session.stackDidChange(count: max(0, count - 1))
      }
    }
  }

  /// Regular in both directions, as on an iPad or the inner display of iPhone Duo, and wide enough
  /// for two panes. A large iPhone in landscape is regular width but too short for them. Read here,
  /// from the whole window, since the search's open inspector narrows it.
  private func isWide(_ size: CGSize) -> Bool {
    horizontalSizeClass == .regular
      && verticalSizeClass == .regular
      && size.width > LayoutMetrics.twoColumnWidthThreshold
  }

  /// Pushes whatever the search's inspector shows when the screen becomes too narrow for it, such
  /// as when iPhone Duo is closed or an iPad window is narrowed, so the lecture stays open and
  /// previewed.
  private func moveInspectorToStack() {
    let routes = session.takeInspectorRoutes()
    guard !routes.isEmpty else { return }
    // Pushed once the screen has settled at its new size.
    Task { @MainActor in
      guard !session.isWide else { return }
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) {
        for route in routes {
          path.append(route)
          session.stackRoutes.append(route)
        }
      }
    }
  }

  /// Takes the lectures and courses pushed above the search back into its inspector when the
  /// screen becomes wide enough for it, such as when iPhone Duo is opened or an iPad window is
  /// widened, so the lecture stays open and previewed beside the results.
  private func moveStackToInspector() {
    let routes = session.stackRoutes
    // Only when they are all that is pushed above the search, with no picker on top of them.
    guard !routes.isEmpty, path.count == routes.count + 1 else { return }
    session.restoreInspector(routes)
    session.stackRoutes = []
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) {
      path.removeLast(routes.count)
    }
  }
}

extension View {
  /// Reports what went wrong with the timetable, such as a lecture that could not be added.
  ///
  /// - Parameter isEnabled: Off while a screen over this one reports it instead.
  func timetableErrorAlert(_ viewModel: TimetableViewModel, isEnabled: Bool = true) -> some View {
    alert(
      viewModel.alertState?.title ?? String(localized: "Error", bundle: .module),
      isPresented: Binding(
        get: { isEnabled && viewModel.isAlertPresented },
        set: { if isEnabled { viewModel.isAlertPresented = $0 } }
      ),
      actions: {
        Button(String(localized: "Okay", bundle: .module), role: .close) { }
      }, message: {
        Text(viewModel.alertState?.message ?? String(localized: "Unexpected Error", bundle: .module))
      }
    )
  }
}
