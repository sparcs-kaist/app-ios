//
//  LectureSearchTimetablePreview.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/10/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import TimetableUI
import TipKit

/// The timetable preview of the full-screen lecture search: one card over the search's navigation
/// stack, the same view on every screen of the search, shown and hidden with a Timetable button in
/// each screen's toolbar. Screens leave room for it at their top.
@MainActor
@Observable
final class LectureSearchTimetablePreview {
  /// Shown when the search opens, so the timetable being added to is in view from the start.
  var isExpanded = true
  /// The height chosen with the handle, which screens leave room for; `nil` until then, for a
  /// default that suits the screen.
  private(set) var height: CGFloat?
  /// The height while the handle is dragged. Screens catch up when the drag ends, so a drag
  /// only resizes the card.
  var dragHeight: CGFloat?
  /// The height of the search's results screen, which sizes the card. Measured there rather than on
  /// each screen, so the card keeps its size as screens of other heights are pushed and popped.
  var containerHeight: CGFloat = 0
  /// Where screens' room for the card begins, in global coordinates; `nil` until first measured.
  /// Measured on the results screen too, so the card stays in place as screens come and go.
  var cardTop: CGFloat?
  /// The screens of the search on screen now that show the card.
  var screens: Set<UUID> = []
  /// How each screen is scrolled, for those that have been on screen.
  @ObservationIgnored fileprivate var scrolls: [UUID: ScreenScroll] = [:]
  /// Whether the search has slid in. Until then its results screen shows the card itself, so that
  /// the card slides in as part of it.
  var hasArrived = false
  /// Likewise, the screen the search is being left from, while that slides out.
  var leavingScreen: UUID?
  /// Set while a screen that is itself a timetable, the class time picker, covers the search.
  var isCovered = false
  /// Observed through its own properties; this only hands it to the card.
  @ObservationIgnored let timetableViewModel: TimetableViewModel

  init(timetableViewModel: TimetableViewModel) {
    self.timetableViewModel = timetableViewModel
  }

  var isShown: Bool {
    isExpanded && !isCovered && !screens.isEmpty && containerHeight > 0 && cardTop != nil
  }

  /// The height screens leave room for.
  var restingHeight: CGFloat {
    clamped(height ?? containerHeight * 0.42)
  }

  /// The room screens leave for the card: its resting height and the space around it.
  var roomHeight: CGFloat {
    Self.topSpacing + restingHeight + Self.bottomSpacing
  }

  /// The card's height, following the handle while it is dragged.
  var displayedHeight: CGFloat {
    dragHeight ?? restingHeight
  }

  /// Whether there is room to resize, which a phone in landscape lacks.
  var isResizable: Bool {
    largestHeight > Self.minimumHeight
  }

  /// Keeps a height chosen for the card, and has the screens leave room for it. A screen at its top
  /// moves along with the card's edge. A scrolled one stays as it is, already showing what the card
  /// uncovered: moving it would have its rows jump, and those above come in late.
  func resize(to height: CGFloat) {
    let resize = {
      self.height = self.clamped(height)
      self.dragHeight = nil
    }
    if let scroll = screens.lazy.compactMap({ self.scrolls[$0] }).first, scroll.isScrolled {
      scroll.keepStill(during: resize)
    } else {
      withAnimation(.smooth(duration: 0.3), resize)
    }
  }

  func clamped(_ height: CGFloat) -> CGFloat {
    min(max(height, Self.minimumHeight), largestHeight)
  }

  /// Leaves room below for the search's filters and field and a couple of results.
  private var largestHeight: CGFloat {
    max(Self.minimumHeight, min(containerHeight - Self.reservedHeight, Self.maximumHeight))
  }

  static let minimumHeight: CGFloat = 120
  static let maximumHeight: CGFloat = 640
  /// Kept free below the card: the filters and search field, and about two results.
  static let reservedHeight: CGFloat = 300
  /// Below this the grid's hour labels and titles no longer fit, so it shows the silhouette.
  static let silhouetteHeight: CGFloat = 260
  /// Space around the card within the room screens leave for it.
  static let topSpacing: CGFloat = 4
  static let bottomSpacing: CGFloat = 12
  /// Shows and hides the card. The screens' room for it grows and shrinks with the same spring,
  /// so the results move in step with the card.
  static let animation: Animation = .spring(duration: 0.4, bounce: 0.2)
}

extension EnvironmentValues {
  /// Set by the full-screen lecture search on its screens that show the preview; `nil` anywhere
  /// else, including its inspector, where the timetable is already beside it.
  @Entry var lectureSearchTimetablePreview: LectureSearchTimetablePreview? = nil
}

extension View {
  /// In the full-screen lecture search, adds the Timetable button and leaves room for the
  /// preview card. Does nothing elsewhere.
  ///
  /// - Parameter sizesCard: Set on the search's results screen, which the card's size and place
  ///   follow. Other screens of the search only fill them in before the results screen has.
  func lectureSearchTimetablePreview(sizesCard: Bool = false) -> some View {
    modifier(LectureSearchTimetablePreviewModifier(sizesCard: sizesCard))
  }
}

private struct LectureSearchTimetablePreviewModifier: ViewModifier {
  let sizesCard: Bool
  @Environment(\.lectureSearchTimetablePreview) private var preview
  @State private var screenID = UUID()
  @State private var isOnScreen = false
  @State private var scroll = ScreenScroll()
  /// The preview this screen is counted in, to leave when the environment's changes.
  @State private var registeredPreview: LectureSearchTimetablePreview?

  // The modifiers apply whether or not there is a preview, so the screen keeps its identity, and
  // with it its state, when the preview comes or goes.
  func body(content: Content) -> some View {
    content
      .background { ScreenScrollReader(scroll: scroll).accessibilityHidden(true) }
      // Room for the card, which floats over the search. A bar, so content scrolls under the
      // card with the scroll edge effect.
      .safeAreaBar(edge: .top, spacing: 0) {
        if let preview, preview.isExpanded, preview.containerHeight > 0 {
          Color.clear
            .frame(height: preview.roomHeight)
            .overlay(alignment: .top) {
              // Just where the one over the search is, which hides meanwhile.
              if preview.leavingScreen == screenID || (sizesCard && !preview.hasArrived) {
                TimetablePreviewCard(preview: preview, isSliding: true)
                  .padding(.horizontal)
                  .contentWidth()
                  .padding(.top, LectureSearchTimetablePreview.topSpacing)
              }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
              // A screen being pushed reports where it is before it is laid out in place.
              guard isOnScreen, sizesCard || preview.cardTop == nil else { return }
              guard preview.cardTop != top else { return }
              // At once: the card stays where it is as screens are pushed and popped.
              withTransaction(Transaction(animation: nil)) {
                preview.cardTop = top
              }
            }
        }
      }
      .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
      .onLeavingForTabs { isLeaving in
        guard let preview else { return }
        withTransaction(Transaction(animation: nil)) {
          if isLeaving {
            if preview.isShown { preview.leavingScreen = screenID }
          } else {
            preview.leavingScreen = nil
            preview.hasArrived = true
          }
        }
      }
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
        // Likewise, the size of a screen being pushed is not yet its size in place.
        guard isOnScreen, let preview, sizesCard || preview.containerHeight == 0,
              preview.containerHeight != height else { return }
        withTransaction(Transaction(animation: nil)) {
          preview.containerHeight = height
        }
      }
      .onAppear {
        isOnScreen = true
        register()
      }
      .onDisappear {
        isOnScreen = false
        register()
      }
      .onChange(of: preview.map(ObjectIdentifier.init)) {
        register()
      }
      .toolbar {
        if let preview {
          ToolbarItem(placement: .topBarTrailing) {
            TimetablePreviewButton(preview: preview)
          }
        }
      }
  }

  /// Counts this screen in the preview it shows while on screen, so the card shows only over
  /// screens with room for it.
  private func register() {
    let current = isOnScreen ? preview : nil
    guard current !== registeredPreview else { return }
    // Without animation: one screen replacing another must not make the card come in again.
    withTransaction(Transaction(animation: nil)) {
      _ = registeredPreview?.screens.remove(screenID)
      _ = current?.screens.insert(screenID)
    }
    registeredPreview?.scrolls[screenID] = nil
    current?.scrolls[screenID] = scroll
    registeredPreview = current
  }
}

/// The scroll view that fills a screen of the search. Reached through UIKit, as SwiftUI moves a
/// scrolled list when the room at its top changes, and has no way to set a list's position.
@MainActor
private final class ScreenScroll {
  /// Anywhere on the screen.
  weak var anchor: UIView?
  private var holding: NSKeyValueObservation?

  /// Whether it is scrolled at all from its top.
  var isScrolled: Bool {
    guard let scrollView else { return false }
    return distanceFromTop(of: scrollView) > 1
  }

  /// Keeps what is on screen in place while `change` changes the room at the top, unless that
  /// leaves a gap above the first row, which it then scrolls to close.
  func keepStill(during change: () -> Void) {
    guard let scrollView else { return change() }
    let position = scrollView.contentOffset.y
    // As it is moved rather than after, which would show it moved for a moment.
    let holding = scrollView.observe(\.contentOffset) { scrollView, _ in
      MainActor.assumeIsolated {
        guard !scrollView.isTracking, scrollView.contentOffset.y != position else { return }
        scrollView.contentOffset.y = position
      }
    }
    self.holding = holding
    change()
    Task {
      // Until the screen has been laid out with its new room.
      try? await Task.sleep(for: .milliseconds(100))
      // Another resize may have taken over.
      guard self.holding === holding else { return }
      self.holding = nil
      if !scrollView.isTracking, distanceFromTop(of: scrollView) < 0 {
        scrollView.setContentOffset(
          CGPoint(x: scrollView.contentOffset.x, y: -scrollView.adjustedContentInset.top),
          animated: true
        )
      }
    }
  }

  private func distanceFromTop(of scrollView: UIScrollView) -> CGFloat {
    scrollView.contentOffset.y + scrollView.adjustedContentInset.top
  }

  /// The largest on the screen, as a row of filters scrolls too.
  private var scrollView: UIScrollView? {
    let screen = sequence(first: anchor as UIResponder?, next: { $0?.next })
      .lazy.compactMap { $0 as? UIViewController }.first { $0.parent is UINavigationController }
    guard let screen else { return nil }
    var views: [UIView] = [screen.view]
    var largest: UIScrollView?
    while let view = views.popLast() {
      if let scrollView = view as? UIScrollView,
         scrollView.bounds.height > (largest?.bounds.height ?? 0) {
        largest = scrollView
      }
      views += view.subviews
    }
    return largest
  }
}

private struct ScreenScrollReader: UIViewRepresentable {
  let scroll: ScreenScroll

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    view.isUserInteractionEnabled = false
    scroll.anchor = view
    return view
  }

  func updateUIView(_ view: UIView, context: Context) { }
}

/// The preview card over the search's navigation stack, placed where its screens leave room.
struct LectureSearchPreviewOverlay: View {
  let preview: LectureSearchTimetablePreview

  var body: some View {
    GeometryReader { proxy in
      // Placed by a stack around the card rather than on it, so the card's transition scales it
      // from its own corner.
      VStack(spacing: 0) {
        if preview.isShown {
          // In a stack, so the card comes and goes as one view with its own transition, not with
          // the fade its grid and silhouette swap with.
          ZStack {
            TimetablePreviewCard(preview: preview)
          }
          .opacity(preview.hasArrived && preview.leavingScreen == nil ? 1 : 0)
          .padding(.horizontal)
          .contentWidth()
          // Slides down into place as it grows and fades in, and back up as it shrinks and fades
          // out. It travels as far as the room screens leave for it, so it moves with the results
          // making way for it, and grows from the corner under the Timetable button.
          .transition(
            .offset(y: -preview.roomHeight)
              .combined(with: .scale(scale: 0.85, anchor: .topTrailing))
              .combined(with: .opacity)
          )
        }
      }
      .padding(.top, max(0, (preview.cardTop ?? 0) - proxy.frame(in: .global).minY) + LectureSearchTimetablePreview.topSpacing)
    }
  }
}

/// Shows or hides the preview. Filled while the preview is shown.
private struct TimetablePreviewButton: View {
  let preview: LectureSearchTimetablePreview

  var body: some View {
    let button = Button(String(localized: "Timetable", bundle: .module), systemImage: "calendar") {
      TogglePreviewTip().invalidate(reason: .actionPerformed)
      TimetableOnboarding.complete(.togglePreview)
      withAnimation(LectureSearchTimetablePreview.animation) {
        preview.isExpanded.toggle()
      }
    }
    .accessibilityAddTraits(preview.isExpanded ? .isSelected : [])

    if preview.isExpanded {
      button.buttonStyle(.glassProminent)
    } else {
      button
    }
  }
}

/// The timetable being added to, with the lecture being looked at drawn in as a candidate.
/// A handle along its bottom edge resizes it; too short for the grid's text, it shows the
/// timetable's silhouette in the proportions of an Apple Watch screen instead.
private struct TimetablePreviewCard: View {
  let preview: LectureSearchTimetablePreview
  /// On a screen sliding in or out, where it is only to be seen.
  var isSliding = false
  /// The card's height minus the drag's translation: where the drag is measured from. Moved
  /// when the drag passes a limit, so moving back takes effect at once.
  @State private var dragAnchor: CGFloat?
  /// Ends the drag when it is cancelled, which does not call `onEnded`.
  @GestureState private var isDragging = false
  /// Changes when a resize crosses between the grid and the silhouette.
  @State private var modeChanges = 0
  /// Set once the card has settled, after the search slides in: a popover presented while its
  /// anchor is still moving is dismissed straight away.
  @State private var isSettled = false
  @Environment(\.timetableTheme) private var theme

  var body: some View {
    let height = preview.displayedHeight
    let showsSilhouette = height < LectureSearchTimetablePreview.silhouetteHeight
    let timetableViewModel = preview.timetableViewModel

    ThemedGridCard {
      Group {
        if showsSilhouette {
          TimetableSilhouetteView(
            timetable: timetableViewModel.timetableWithCandidate,
            // Faint, so the lectures stand out, and readable over a themed background too.
            trackColor: (theme.gridLabelColor ?? .primary).opacity(0.07),
            candidateLectureID: timetableViewModel.candidateLecture?.id
          )
          .padding(.bottom, Self.handleRoom)
          .transition(.opacity)
        } else {
          TimetableGrid(
            selectedTimetable: timetableViewModel.timetableWithCandidate,
            candidateLecture: timetableViewModel.candidateLecture,
            placement: .view
          )
          .transition(.opacity)
        }
      }
      // A preview only: lectures in it are opened from the results.
      .allowsHitTesting(false)
      .animation(.smooth(duration: 0.2), value: showsSilhouette)
    }
    // An opaque base, since the card floats over the results.
    .background(Color.secondarySystemGroupedBackground, in: .rect(cornerRadius: 28))
    .animation(.smooth(duration: 0.3)) { card in
      card.frame(width: showsSilhouette ? height * Self.watchAspectRatio : nil)
    }
    .frame(height: height)
    .overlay(alignment: .bottom) {
      resizeHandle
    }
    // Light, as on the timetable's share cards: enough to lift it off the results.
    .shadow(color: .black.opacity(0.04), radius: 2, y: 1)
    .shadow(color: .black.opacity(0.08), radius: 16, y: 8)
    // Under the Timetable button that shows it.
    .frame(maxWidth: .infinity, alignment: .trailing)
    // Only for resizing by hand, not for a screen or keyboard that changes the default height.
    .sensoryFeedback(.selection, trigger: modeChanges)
    .onChange(of: isDragging) { _, isDragging in
      if !isDragging {
        endDrag()
      }
    }
  }

  private var resizeHandle: some View {
    Capsule()
      .fill(.gray.opacity(0.6))
      .frame(width: 36, height: 5)
      .padding(.bottom, 6)
      // Taller than it looks, so it is easy to catch.
      .frame(maxWidth: .infinity, minHeight: 28, alignment: .bottom)
      .contentShape(.rect)
      .gesture(
        // From the first touch, and in global space, since the handle moves with the edge it
        // resizes.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
          .updating($isDragging) { _, isDragging, _ in
            isDragging = true
          }
          .onChanged { value in
            drag(by: value.translation.height)
          }
          .onEnded { _ in
            endDrag()
          }
      )
      .accessibilityElement()
      .accessibilityLabel(Text("Timetable Preview Height", bundle: .module))
      .accessibilityValue(Text(preview.displayedHeight < LectureSearchTimetablePreview.silhouetteHeight
        ? String(localized: "Compact", bundle: .module)
        : String(localized: "Detailed", bundle: .module)))
      .accessibilityAdjustableAction { direction in
        switch direction {
        case .increment: setHeight(preview.restingHeight + Self.accessibilityStep)
        case .decrement: setHeight(preview.restingHeight - Self.accessibilityStep)
        @unknown default: break
        }
      }
      .popoverTip(isSettled && !isSliding && preview.isResizable ? ResizePreviewTip() : nil, arrowEdge: .top)
      .task {
        try? await Task.sleep(for: .seconds(1))
        isSettled = true
      }
  }

  private func drag(by translation: CGFloat) {
    // Too short a screen to resize on, such as a phone in landscape: keep the size chosen on a
    // taller one rather than overwrite it with the minimum.
    guard preview.isResizable else { return }
    let anchor = dragAnchor ?? preview.displayedHeight - translation
    let height = preview.clamped(anchor + translation)
    dragAnchor = height - translation
    let wasSilhouette = preview.displayedHeight < LectureSearchTimetablePreview.silhouetteHeight
    preview.dragHeight = height
    if (height < LectureSearchTimetablePreview.silhouetteHeight) != wasSilhouette {
      modeChanges += 1
    }
  }

  /// Keeps the height the drag reached, and lets the screens catch up with it.
  private func endDrag() {
    dragAnchor = nil
    guard let dragHeight = preview.dragHeight else { return }
    ResizePreviewTip().invalidate(reason: .actionPerformed)
    TimetableOnboarding.complete(.resizePreview)
    preview.resize(to: dragHeight)
  }

  private func setHeight(_ height: CGFloat) {
    guard preview.isResizable else { return }
    ResizePreviewTip().invalidate(reason: .actionPerformed)
    TimetableOnboarding.complete(.resizePreview)
    let wasSilhouette = preview.restingHeight < LectureSearchTimetablePreview.silhouetteHeight
    preview.resize(to: height)
    if (preview.restingHeight < LectureSearchTimetablePreview.silhouetteHeight) != wasSilhouette {
      modeChanges += 1
    }
  }

  /// Width to height of an Apple Watch screen, such as the 45mm's 396 by 484 pixels.
  private static let watchAspectRatio: CGFloat = 396 / 484
  /// Keeps the silhouette's blocks clear of the handle.
  private static let handleRoom: CGFloat = 8
  private static let accessibilityStep: CGFloat = 60
}

