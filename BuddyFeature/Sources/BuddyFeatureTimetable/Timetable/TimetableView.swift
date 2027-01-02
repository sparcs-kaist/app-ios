//
//  TimetableView.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 28/02/2026.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import FirebaseAnalytics
import TimetableUI
import TipKit
import AppIntents
import UIKit

public struct TimetableView: View {
  @Bindable private var viewModel: TimetableViewModel

  @State private var editingActivity: TimetableActivity?
  @State private var sharedImage: TimetableShareImage?
  /// Offered after a screenshot, with the timetable as its share image.
  @State private var screenshotShareImage: TimetableShareImage?
  /// A screenshot taken while the scene was inactive, such as under the full-screen screenshot
  /// preview, waiting to be offered once the scene is active again.
  @State private var isScreenshotSharePending = false
  /// Whether the timetable itself is on screen, not covered by a pushed screen or another tab.
  @State private var isTimetableVisible = false
  /// Whether the selector's rename alert or delete confirmation is up.
  @State private var isSelectorDialogPresented = false
  @State private var selectedLecture: LectureItem? = nil
  @State private var showSearchSheet: Bool = false
	@State private var showActivityCreationSheet: Bool = false
  @State private var showFriends = false
  @State private var selectedDetent: PresentationDetent = .medium
  @State private var scrollPosition = ScrollPosition(edge: .top)
  @State private var path = NavigationPath()
  /// The full-screen lecture search, while it is open.
  @State private var searchSession: LectureSearchSession?
  @AppStorage(LectureSearchStyle.storageKey) private var lectureSearchStyle: LectureSearchStyle = .standard
  /// Shared with the Credits screen, so its data loads once and grade edits show here too.
  @State private var creditViewModel = CreditCalculationViewModel()
  @Namespace private var creditsTransition
  @Namespace private var friendsTransition
  private let startEditingTip = StartEditingTip()
  private let addEventTip = AddEventTip()
  /// Friends, sharing, then asking Siri, once the onboarding is over.
  @State private var followUpTips = TipGroup(.ordered) {
    FindFriendsTip()
    ShareTimetableTip()
    AskSiriTip()
  }
  @State private var isSiriTipVisible = true
  @Environment(\.timetableSiriTipIntent) private var siriTipIntent

  /// Non-nil only while an active fold runs vertically through the two-column
  /// layout; see `FoldSplit`.
  @State private var foldSplit: FoldSplit?

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.verticalSizeClass) private var verticalSizeClass

  /// Keeps the grid usable on short (landscape) screens where `80%` of the
  /// available height would otherwise squash it.
  private static let minimumGridHeight: CGFloat = 500

  public var body: some View {
    GeometryReader { reader in
      NavigationStack(path: $path) {
        ScrollView {
          content(
            gridHeight: max(reader.size.height * 0.8, Self.minimumGridHeight),
            isWide: reader.size.width > LayoutMetrics.twoColumnWidthThreshold
          )
          .padding()
        }
        .onAppear { isTimetableVisible = true }
        .onDisappear { isTimetableVisible = false }
        .scrollPosition($scrollPosition)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable {
          // Credits too: My Table can change on the server, e.g. during add/drop.
          async let timetable: Void = viewModel.refresh()
          async let credits: Void = creditViewModel.refresh()
          _ = await (timetable, credits)
        }
        .background {
          BackgroundGradientView(color: .pink)
            .ignoresSafeArea()
        }
        .navigationTitle(String(localized: "Timetable", bundle: .module))
        .toolbarTitleDisplayMode(.inlineLarge)
        .background(Color.systemGroupedBackground)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button(String(localized: "Friends", bundle: .module), systemImage: "person.2") {
              FindFriendsTip().invalidate(reason: .actionPerformed)
              showFriends = true
            }
          }
          .matchedTransitionSource(id: "friends", in: friendsTransition)

          ToolbarSpacer(.fixed, placement: .topBarTrailing)

          ToolbarItem(placement: .topBarTrailing) {
						Menu("Add Event", systemImage: "square.badge.plus") {
							Button(String(localized: "Add Lecture", bundle: .module), systemImage: "book.badge.plus") {
								addEventTip.invalidate(reason: .actionPerformed)
								TimetableOnboarding.complete(.addButton)
								openLectureSearch()
							}
							
							Button(String(localized: "New Activity", bundle: .module), systemImage: "calendar.badge.plus") {
								addEventTip.invalidate(reason: .actionPerformed)
								TimetableOnboarding.complete(.addButton)
								showActivityCreationSheet = true
							}
						}
						.disabled(!canAddEvent)
          }
        }
        .navigationDestination(for: TimetableRoute.self) { route in
          switch route {
          case .credits:
            CreditCalculationView(viewModel: creditViewModel)
              .navigationTransition(.zoom(sourceID: CreditsSummaryCard.transitionID, in: creditsTransition))
          }
        }
        // Over the tab bar rather than pushed with it hidden: going back from a push while searching
        // left the search field and keyboard over the timetable, in place of its bars.
        .fullScreenCover(isPresented: $showFriends) {
          NavigationStack {
            FriendsListView()
          }
          .dismissesOnDeepLink()
          .navigationTransition(.zoom(sourceID: "friends", in: friendsTransition))
        }
        .pushOverTabBar(item: $searchSession) { session in
          if let selectedSemester = viewModel.selectedSemester {
            LectureSearchCover(
              session: session,
              timetableDisplayName: displayName,
              selectedSemester: selectedSemester
            )
            .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { _ in
              searchSession = nil
            }
          }
        }
        .onChange(of: searchSession == nil) { _, isClosed in
          // The lecture that was open in the search is no longer previewed.
          if isClosed {
            viewModel.candidateLecture = nil
          }
        }
        .sheet(item: $selectedLecture) { (item: LectureItem) in
          NavigationStack {
            LectureDetailView(
              lecture: item.lecture,
              onAdd: nil,
              lectureClass: item.lectureClass,
              syllabusURL: viewModel.selectedSemester.flatMap {
                item.lecture.syllabusURL(year: $0.year, semester: $0.semesterType)
              }
            )
            // On a short screen, such as a phone in landscape or iPhone Duo's outer display, the
            // sheet covers the timetable and its bar is vertical; Close leads that bar.
            .toolbar {
              ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
                  selectedLecture = nil
                }
              }
            }
            .presentationDragIndicator(.visible)
            .presentationDetents([.medium, .large])
            .trailingPresentationPlacement()
          }
        }
        .sheet(isPresented: $showSearchSheet) {
          if let selectedSemester = viewModel.selectedSemester {
            LectureSearchView(
              detent: $selectedDetent,
              timetableDisplayName: displayName,
              timetable: viewModel.timetable,
              selectedSemester: selectedSemester,
              candidateLecture: $viewModel.candidateLecture,
              onAdd: { lecture, replacingConflicts in
                Task {
                  await viewModel.addLecture(lecture: lecture, replacingConflicts: replacingConflicts)
                }
              }
            )
            .trailingPresentationPlacement()
            .dismissesOnDeepLink()
            .onAppear {
              selectedDetent = .medium
            }
          }
        }
				.sheet(isPresented: $showActivityCreationSheet) {
					activityEditor()
						.presentationDragIndicator(.visible)
						.trailingPresentationPlacement()
				}
        .sheet(item: $editingActivity) { activity in
          activityEditor(activity: activity)
            .presentationDragIndicator(.visible)
            .trailingPresentationPlacement()
        }
        .sheet(item: $sharedImage) { item in
          ActivityView(
            activityItems: [item.source],
            applicationActivities: [InstagramStoryActivity(
              appID: Constants.metaAppID,
              backgroundColorHex: item.backgroundColorHex
            )]
          )
          .dismissesOnDeepLink()
        }
        .sheet(item: $screenshotShareImage) { item in
          TimetableShareSheet(item: item)
            .dismissesOnDeepLink()
        }
        .task {
          for await _ in NotificationCenter.default.notifications(named: UIApplication.userDidTakeScreenshotNotification) {
            offerShareAfterScreenshot()
          }
        }
        .analyticsScreen(name: "Timetable", class: String(describing: Self.self))
      }
      // The full-screen search reports its own, over the timetable.
      .timetableErrorAlert(viewModel, isEnabled: searchSession == nil)
    }
    .timetableThemeFromSettings()
    .task { await viewModel.observeConnectivity() }
    .task { await TimetableOnboarding.observeTips() }
    .onChange(of: viewModel.selectedTimetableID, initial: true) { _, id in
      // A table of the user's own, however it was chosen or made, is what the first tip asks for.
      if id != nil {
        startEditingTip.invalidate(reason: .actionPerformed)
        TimetableOnboarding.complete(.startEditing)
      }
    }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .active:
        Task { await viewModel.refresh() }
        if isScreenshotSharePending {
          isScreenshotSharePending = false
          offerShareAfterScreenshot()
        }
      case .background:
        // Left the app rather than just looking at the screenshot: the offer is stale.
        isScreenshotSharePending = false
      default:
        break
      }
    }
  }

  // MARK: - Layout

  @ViewBuilder
  private func content(gridHeight: CGFloat, isWide: Bool) -> some View {
    // Built once and placed per layout: bottom of the right column when wide,
    // bottom of the page otherwise.
    let creditsCard = CreditsSummaryCard(
      gpa: creditViewModel.overallSummary.gpa,
      earnedCredits: creditViewModel.overallSummary.earnedCredits,
      graduationCredits: creditViewModel.requirements.graduation,
      isReady: creditViewModel.isOverallSummaryReady,
      isEnabled: creditViewModel.state != .loading,
      namespace: creditsTransition,
      onTap: { path.append(TimetableRoute.credits) }
    )
    // Loads the first time the card scrolls into view, not when the screen opens:
    // it fetches every semester. `load()` ignores repeat calls.
    .onScrollVisibilityChange(threshold: 0.1) { isVisible in
      if isVisible { Task { await creditViewModel.load() } }
    }

    VStack(spacing: 28) {
      selector(isWide: isWide)
      if viewModel.showsSavedStatus || viewModel.loadError != nil {
        offlineStatus
      }
      if showsStartEditingTip {
        TipView(startEditingTip) { action in
          Task {
            switch action.id {
            case StartEditingTip.newTable: await viewModel.createTable()
            case StartEditingTip.duplicateMyTable: await viewModel.duplicateTable()
            default: break
            }
          }
        }
        .tint(.pink)
      } else if canAddEvent {
        TipView(addEventTip)
          .tint(.pink)
      }
      if let tip = followUpTips.currentTip as? FindFriendsTip {
        TipView(tip)
          .tint(.pink)
      }
      siriTip
      if isWide {
        // Leverage the wider screen: lay the supporting cards out in two
        // columns instead of one long vertical scroll. When the device is
        // half-folded the gutter widens to the fold band and the grid is pinned
        // to the leading half, so neither column is cut in two by the crease.
        HStack(alignment: .top, spacing: foldSplit?.gutter ?? 28) {
          gridCard(height: gridHeight)
            .frame(minWidth: foldSplit?.leadingWidth, maxWidth: foldSplit?.leadingWidth ?? .infinity)

          VStack(spacing: 28) {
						lectureListCard
            creditGraphCard
            summaryCard
            creditsCard
          }
          .frame(maxWidth: .infinity)
        }
        .foldSplit($foldSplit)
        .animation(.snappy, value: foldSplit)
      } else {
				gridCard(height: gridHeight)
        lectureListCard
        creditGraphCard
        summaryCard
        creditsCard
      }
    }
  }

  // MARK: - Cards

	private func selector(isWide: Bool) -> some View {
    CompactTimetableSelector(
      semesters: viewModel.semesters,
      selectedSemester: $viewModel.selectedSemester,
      timetables: viewModel.timetables,
      selectedTimetableID: $viewModel.selectedTimetableID,
      createTimetable: {
        await viewModel.createTable()
      },
      duplicateTimetable: {
        await viewModel.duplicateTable()
      },
      isDuplicating: viewModel.isDuplicatingTable,
      renameTimetable: { title in
        await viewModel.renameTable(title: title)
      },
      deleteTimetable: {
        await viewModel.deleteTable()
      },
      shareTimetable: shareTimetable,
      canShareTimetable: viewModel.selectedSemester != nil && viewModel.timetable != nil,
			isWide: isWide,
      isReadOnly: viewModel.isReadOnly,
      shareTip: showsShareTip ? followUpTips.currentTip as? ShareTimetableTip : nil
    )
    // The search sheet leaves the timetable usable behind it for scrolling, but it searches and
    // adds to one semester's table, so neither may change, nor the table be renamed or deleted.
    .disabled(showSearchSheet)
    .redacted(reason: viewModel.isLoading ? .placeholder : [])
    .onPreferenceChange(TimetableSelectorDialogKey.self) { isSelectorDialogPresented = $0 }
  }

  private func gridCard(height: CGFloat) -> some View {
    ThemedGridCard {
      TimetableGrid(
        selectedTimetable: viewModel.timetableWithCandidate,
        candidateLecture: viewModel.candidateLecture,
        selectedLecture: { selectedLecture in
          showLectureDetail(selectedLecture)
        },
        onDelete: viewModel.isReadOnly ? nil : { lecture in
          Task {
            await viewModel.deleteLecture(lecture: lecture)
          }
        },
        onEditActivity: viewModel.isReadOnly || viewModel.selectedTimetableID == nil || showSearchSheet ? nil : { editingActivity = $0 },
        onDeleteActivity: viewModel.isReadOnly || viewModel.selectedTimetableID == nil ? nil : { activity in
          Task { await viewModel.deleteActivity(activity) }
        },
        placement: .view
      )
      .animation(nil, value: viewModel.selectedSemester)
    }
    .frame(height: height)
  }

  @ViewBuilder
  private func activityEditor(activity: TimetableActivity? = nil) -> some View {
    if let id = viewModel.selectedTimetableID, viewModel.timetable?.id == String(id) {
      ActivityCreationView(
        timetable: viewModel.timetable, timetableTitle: displayName, activity: activity,
        onSave: viewModel.isReadOnly ? nil : { draft in try await viewModel.saveActivity(timetableID: id, activityID: activity?.id, draft: draft) },
        onRefresh: { try await viewModel.refreshActivities(timetableID: id) }
      )
    }
  }

  private var offlineStatus: some View {
    HStack(alignment: .top) {
      Image(systemName: viewModel.isOffline ? "wifi.slash" : "clock.arrow.circlepath")
      VStack(alignment: .leading, spacing: 4) {
        Text(viewModel.isOffline
          ? String(localized: "Offline", bundle: .module)
          : String(localized: "Showing saved information", bundle: .module))
          .fontWeight(.medium)
        if let error = viewModel.loadError {
          Text(error)
        } else if let date = viewModel.lastUpdated {
          Text("Last updated \(date.formatted(date: .abbreviated, time: .shortened))", bundle: .module)
        }
      }
      Spacer()
      Button(String(localized: "Retry", bundle: .module)) {
        Task { await viewModel.refresh() }
      }
    }
    .font(.footnote)
    .foregroundStyle(.secondary)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .contain)
  }

  /// Opens lecture search in the way chosen in Settings.
  private func openLectureSearch() {
    switch lectureSearchStyle {
    case .sheet:
      // Start from the top of the grid, which the search sheet leaves visible.
      withAnimation(.smooth) {
        scrollPosition.scrollTo(edge: .top)
      }
      showSearchSheet = true
    case .fullScreen:
      let session = LectureSearchSession(timetableViewModel: viewModel)
      // Too short a screen for the preview, the filters and the results together, such as a phone
      // in landscape or the outer display of iPhone Duo: the search opens on the results, with the
      // timetable a tap away.
      session.preview.isExpanded = verticalSizeClass != .compact
      searchSession = session
    }
  }

  /// Opens a lecture's details, unless lecture search is open: the timetable stays usable behind
  /// that sheet, but a second sheet cannot be presented over it.
  private func showLectureDetail(_ lecture: LectureItem) {
    guard !showSearchSheet else { return }
    selectedLecture = lecture
  }

  private var lectureListCard: some View {
    LectureList(
      lectures: viewModel.timetable?.lectures,
      isLoading: viewModel.loadError == nil,
      activities: viewModel.timetable?.activities,
      selectedLecture: { selectedLecture in
        showLectureDetail(selectedLecture)
      }
    )
    .timetableCardStyle()
  }

  private var creditGraphCard: some View {
    TimetableCreditGraph(selectedTimetable: viewModel.timetable)
      .timetableCardStyle()
  }

  private var summaryCard: some View {
    TimetableSummaryView(selectedTimetable: viewModel.timetable)
      .timetableCardStyle()
  }

  private var displayName: String {
    guard let timetable = selectedTimetable else {
      if let id = viewModel.selectedTimetableID {
        return String(localized: "Timetable \(id)", bundle: .module)
      }
      return String(localized: "Academic Timetable", bundle: .module)
    }
    return timetable.title.isEmpty ? String(localized: "Untitled", bundle: .module) : timetable.title
  }

  private func shareTimetable() {
    ShareTimetableTip().invalidate(reason: .actionPerformed)
    sharedImage = makeShareImage()
  }

  /// Shows the share sheet when the screenshot was of the timetable, and nothing covers it.
  private func offerShareAfterScreenshot() {
    // The full-screen screenshot preview makes the scene inactive as the notification arrives.
    guard scenePhase == .active else {
      isScreenshotSharePending = isTimetableVisible
      return
    }
    guard isTimetableVisible,
      !showSearchSheet, searchSession == nil, !showActivityCreationSheet, !showFriends, editingActivity == nil,
      selectedLecture == nil, sharedImage == nil, screenshotShareImage == nil,
      !viewModel.isAlertPresented, !isSelectorDialogPresented
    else { return }
    screenshotShareImage = makeShareImage()
  }

  /// Renders the timetable as an image to share, or reports why it could not.
  private func makeShareImage() -> TimetableShareImage? {
    guard let semester = viewModel.selectedSemester, let timetable = viewModel.timetable else { return nil }
    let theme = TimetableThemeStore().selectedTheme
    // Themes without a background use the light system background for exports.
    let backgroundColorHex = theme.backgroundColorHex ?? "F2F2F7"

    // Render a separate view so the exported image excludes editing controls
    // and any lecture that is only being previewed in search.
    let renderer = ImageRenderer(content:
      TimetableShareRenderingView(semester: semester, timetable: timetable)
        .timetableTheme(theme)
        .environment(\.colorScheme, .light)
    )
    renderer.scale = 3
    renderer.isOpaque = false

    do {
      guard let stickerImage = renderer.uiImage else { throw CocoaError(.fileWriteUnknown) }
      // Give regular image exports a visible theme-colored border. Instagram
      // receives the original transparent sticker without this extra padding.
      let padding: CGFloat = 24
      let imageSize = CGSize(
        width: stickerImage.size.width + padding * 2,
        height: stickerImage.size.height + padding * 2
      )
      let format = UIGraphicsImageRendererFormat()
      format.scale = stickerImage.scale
      format.opaque = true
      let image = UIGraphicsImageRenderer(size: imageSize, format: format).image { context in
        let bounds = CGRect(origin: .zero, size: imageSize)
        UIColor(Color(hex: backgroundColorHex)).setFill()
        context.fill(bounds)
        stickerImage.draw(in: CGRect(origin: CGPoint(x: padding, y: padding), size: stickerImage.size))
      }
      let title = "\(semester.description) - \(displayName)"
      let source = try ImageActivityItemSource(image: image, title: title, instagramStoryImage: stickerImage)
      return TimetableShareImage(name: displayName, source: source, backgroundColorHex: backgroundColorHex)
    } catch {
      viewModel.alertState = AlertState(
        title: String(localized: "Error", bundle: .module),
        message: String(localized: "Unable to create the timetable image. Please try again.", bundle: .module)
      )
      viewModel.isAlertPresented = true
      return nil
    }
  }

  private var selectedTimetable: TimetableSummary? {
    viewModel.timetables.first(where: { $0.id == viewModel.selectedTimetableID })
  }

  // MARK: - Tips

  /// Whether the add button works: a table of the user's own, loaded, with nothing in the way.
  private var canAddEvent: Bool {
    !viewModel.isReadOnly
      && viewModel.selectedTimetableID != nil
      && viewModel.timetable?.id == viewModel.selectedTimetableID.map(String.init)
      && !showSearchSheet
  }

  /// On My Table, once it has loaded and can be copied.
  private var showsStartEditingTip: Bool {
    viewModel.selectedTimetableID == nil && !viewModel.isReadOnly && !viewModel.isLoading
  }

  /// Once the timetable has enough in it to be worth sharing.
  private var showsShareTip: Bool {
    path.isEmpty && !showSearchSheet && (viewModel.timetable?.lectures.count ?? 0) >= 3
  }

  @ViewBuilder
  private var siriTip: some View {
    if followUpTips.currentTip is AskSiriTip, let siriTipIntent, !(viewModel.timetable?.lectures.isEmpty ?? true) {
      SiriTipView(intent: siriTipIntent, isVisible: $isSiriTipVisible)
        .onChange(of: isSiriTipVisible) { _, isVisible in
          if !isVisible {
            AskSiriTip().invalidate(reason: .tipClosed)
          }
        }
    }
  }

  public init(_ viewModel: TimetableViewModel) {
    self.viewModel = viewModel
  }
}

/// A screen pushed from the timetable.
enum TimetableRoute: Hashable {
  case credits
}

struct TimetableShareImage: Identifiable {
  let id = UUID()
  /// The timetable's name, as the timetable shows it.
  let name: String
  let source: ImageActivityItemSource
  let backgroundColorHex: String
}

// MARK: - Card Styling

/// The grid's card. A separate view because `TimetableView` injects the theme on
/// its own body, and a view never observes environment values it sets there.
/// A theme that opts into a background replaces the card's usual fill and glass.
public struct ThemedGridCard<Content: View>: View {
  @Environment(\.timetableTheme) private var theme
  @ViewBuilder let content: Content

  public var body: some View {
    if let background = theme.backgroundColor {
      content
        .padding()
        .background(background, in: .rect(cornerRadius: 28))
    } else {
      content
        .timetableCardStyle()
    }
  }
}

private struct TimetableCardStyle: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme

  let isGlass: Bool

  private var showsGlass: Bool { isGlass && colorScheme == .dark }

  func body(content: Content) -> some View {
    content
      .padding()
      .background(showsGlass ? .clear : Color.secondarySystemGroupedBackground, in: .rect(cornerRadius: 28))
      .glassEffect(showsGlass ? .regular : .identity, in: .rect(cornerRadius: 28))
  }
}

extension View {
  /// The shared rounded card treatment used by every timetable section: a plain fill in light mode
  /// and glass in dark mode, or the plain fill in both when `isGlass` is false.
  func timetableCardStyle(isGlass: Bool = true) -> some View {
    modifier(TimetableCardStyle(isGlass: isGlass))
  }
}
