//
//  PlaceReviewViews.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 14/11/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// Five stars filled to `rating`, in the colour of the text around them, as the App Store draws
/// them. Halves round to the nearest half star.
struct StarRatingView: View {
  let rating: Double

  var body: some View {
    HStack(spacing: 1) {
      ForEach(1...5, id: \.self) { star in
        Image(systemName: symbolName(for: star))
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("\(rating, format: .number.precision(.fractionLength(0...1))) out of 5 stars", bundle: .module))
  }

  private func symbolName(for star: Int) -> String {
    let rounded = (rating * 2).rounded() / 2
    if rounded >= Double(star) { return "star.fill" }
    if rounded >= Double(star) - 0.5 { return "star.leadinghalf.filled" }
    return "star"
  }
}

/// Five stars to tap, in the app's tint. Tapping the one already chosen keeps it, so a rating can't
/// be cleared by accident.
struct StarRatingPicker: View {
  @Binding var rating: Int
  var size: CGFloat = 34
  /// Whether VoiceOver sets the stars as one value, by swiping through them. Without it each star is
  /// a button of its own, for where choosing one has an effect at once.
  var isAdjustable = true

  var body: some View {
    if isAdjustable {
      stars
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Rating", bundle: .module))
        .accessibilityValue(Text("\(rating) out of 5 stars", bundle: .module))
        .accessibilityAdjustableAction { direction in
          switch direction {
          case .increment: rating = min(rating + 1, 5)
          case .decrement: rating = max(rating - 1, 1)
          @unknown default: break
          }
        }
    } else {
      stars
    }
  }

  private var stars: some View {
    HStack(spacing: size / 3) {
      ForEach(1...5, id: \.self) { star in
        Button {
          rating = star
        } label: {
          Image(systemName: star <= rating ? "star.fill" : "star")
            .font(.system(size: size))
            .foregroundStyle(.tint)
            .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(star) out of 5 stars", bundle: .module))
        .accessibilityAddTraits(star == rating ? .isSelected : [])
      }
    }
    .sensoryFeedback(.selection, trigger: rating)
  }
}

extension PlaceReviewSort {
  var title: String {
    switch self {
    case .helpful: String(localized: "Most Helpful", bundle: .module)
    case .favorable: String(localized: "Most Favorable", bundle: .module)
    case .critical: String(localized: "Most Critical", bundle: .module)
    case .recent: String(localized: "Most Recent", bundle: .module)
    }
  }
}

/// A place's ratings and reviews on its card, laid out as the App Store lays out an app's: a title
/// that opens every review, the average beside its stars, the reviews in a row that scrolls
/// sideways, then stars to tap and a button to write. Shows nothing for a place that doesn't take
/// any, such as a gate.
struct PlaceReviewsSection: View {
  /// As many reviews as the card shows before the page with them all.
  private static let cardLimit = 10

  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  @State private var showsAllReviews = false
  @State private var isComposing = false

  private var reviews: PlaceReviews {
    viewModel.reviews(for: place)
  }

  var body: some View {
    if place.category.acceptsReviews {
      let reviews = reviews
      let isLoading = reviews.phase == .loading
      VStack(alignment: .leading, spacing: 12) {
        header

        if let summary = reviews.summary {
          HStack {
            Text(summary.average, format: .number.precision(.fractionLength(1)))
              .font(.system(size: 56, weight: .bold, design: .rounded))
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
              StarRatingView(rating: summary.average)
                .font(.subheadline)
              Text("\(summary.count) Ratings", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
          }
          .accessibilityElement(children: .combine)
        } else if reviews.isSummaryKnown || isLoading {
          // Greyed out while loading, so that what comes in takes the same room.
          Text("No ratings yet. Be the first to share what you think.", bundle: .module)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .redacted(reason: reviews.isSummaryKnown ? [] : .placeholder)
            .accessibilityHidden(!reviews.isSummaryKnown)
        }

        if reviews.phase == .failed {
          PlaceReviewsRetryRow(place: place, viewModel: viewModel)
        }

        // Photos come between the rating and the reviews they were attached to.
        if !reviews.photos.isEmpty {
          ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
              ForEach(reviews.photos) { photo in
                PlacePhotoView(photo: photo, category: place.category)
                  .frame(width: 130, height: 130)
                  .clipShape(.rect(cornerRadius: 16, style: .continuous))
              }
            }
          }
          .frame(height: 130)
          .scrollIndicators(.hidden)
          .scrollClipDisabled()
        }

        if !reviews.listed.isEmpty {
          Text(reviews.sort.title)
            .font(.footnote.weight(.semibold))

          // Side by side, as the App Store has them: each card leaves the next one peeking in.
          ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
              ForEach(reviews.listed.prefix(Self.cardLimit)) { review in
                PlaceReviewCard(review: review, place: place, viewModel: viewModel, lineLimit: 6)
                  .containerRelativeFrame(.horizontal) { width, _ in
                    reviews.listed.count == 1 ? width : width * 0.9
                  }
              }
            }
            .scrollTargetLayout()
          }
          .scrollTargetBehavior(.viewAligned)
          .scrollIndicators(.hidden)
          .scrollClipDisabled()
        }

        // Until the user's own are here, there is no telling whether stars would be a second review.
        if reviews.isMineKnown || isLoading {
          PlaceRateControls(place: place, viewModel: viewModel) { isComposing = true }
            .padding(.top, 4)
            .redacted(reason: reviews.isMineKnown ? [] : .placeholder)
            .disabled(!reviews.isMineKnown)
            .accessibilityHidden(!reviews.isMineKnown)
        }
      }
      .animation(.snappy, value: reviews.listed.map(\.id))
      .sheet(isPresented: $showsAllReviews) {
        PlaceReviewsView(place: place, viewModel: viewModel)
      }
      .reviewComposeSheet(isPresented: $isComposing, place: place, viewModel: viewModel)
    }
  }

  /// The title, with a chevron that opens every review once there are some to open.
  @ViewBuilder
  private var header: some View {
    let title = Text("Ratings & Reviews", bundle: .module)
      .font(.title3.weight(.bold))

    // A rating without words isn't among the listed ones, but its author can find it there.
    if reviews.listed.isEmpty && reviews.mine.isEmpty {
      title
    } else {
      Button {
        showsAllReviews = true
      } label: {
        HStack(spacing: 4) {
          title
          Image(systemName: "chevron.right")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.secondary)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint(Text("Shows all reviews", bundle: .module))
    }
  }
}

/// Every review of a place on a page of its own, as the App Store's "Ratings & Reviews": the
/// average beside a bar for each number of stars, stars to tap, a button to write, then the reviews
/// in the order picked from the menu, or only the user's own.
struct PlaceReviewsView: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  @Environment(\.dismiss) private var dismiss
  @Environment(\.isDraftingReview) private var isDraftingReview
  @State private var wantsOnlyMine = false
  @State private var isComposing = false

  private var sort: Binding<PlaceReviewSort> {
    Binding(
      get: { viewModel.reviews(for: place).sort },
      set: { sort in Task { await viewModel.loadReviews(for: place, sort: sort) } }
    )
  }

  var body: some View {
    let reviews = viewModel.reviews(for: place)
    // Back to everyone's once the last of the user's own is deleted.
    let showsOnlyMine = wantsOnlyMine && !reviews.mine.isEmpty
    let shown = showsOnlyMine ? reviews.mine : reviews.listed
    NavigationStack {
      ScrollView {
        VStack(spacing: 16) {
          if let summary = reviews.summary {
            RatingBreakdown(summary: summary)
            Divider()
          }

          if reviews.isMineKnown {
            PlaceRateControls(place: place, viewModel: viewModel) { isComposing = true }
          }

          HStack {
            if !reviews.mine.isEmpty {
              myReviewsFilter(isOn: showsOnlyMine)
            }
            Spacer()
            Menu {
              Picker(String(localized: "Sort", bundle: .module), selection: sort) {
                ForEach(PlaceReviewSort.allCases, id: \.self) { sort in
                  Text(sort.title).tag(sort)
                }
              }
            } label: {
              HStack(spacing: 4) {
                Text(reviews.sort.title)
                Image(systemName: "chevron.down")
                  .imageScale(.small)
              }
              .font(.footnote.weight(.semibold))
            }
            // The user's own are few, and always newest first.
            .disabled(showsOnlyMine)
          }

          if reviews.phase == .failed {
            PlaceReviewsRetryRow(place: place, viewModel: viewModel)
          }

          LazyVStack(spacing: 12) {
            ForEach(shown) { review in
              PlaceReviewCard(review: review, place: place, viewModel: viewModel, lineLimit: nil)
            }
            if !showsOnlyMine, let cursor = reviews.nextCursor {
              // A row that kept asking by itself would spin for as long as there is no connection.
              if reviews.hasNextPageFailed {
                LoadFailedNote(String(localized: "Couldn’t load more reviews.", bundle: .module), alignment: .center) {
                  await viewModel.loadMoreReviews(for: place)
                }
                .padding()
              } else {
                ProgressView()
                  .padding()
                  .task(id: cursor) {
                    // Not tied to this row, which goes away as soon as the page is asked for.
                    Task { await viewModel.loadMoreReviews(for: place) }
                  }
              }
            }
          }
          .animation(.snappy, value: shown.map(\.id))
        }
        .padding()
        .contentWidth()
      }
      .navigationTitle(String(localized: "Ratings & Reviews", bundle: .module))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) {
            dismiss()
          }
        }
      }
    }
    .reviewComposeSheet(isPresented: $isComposing, place: place, viewModel: viewModel)
    .dismissesOnDeepLink(isEnabled: !isDraftingReview.wrappedValue)
  }

  /// Narrows the list to the user's own reviews, bare star ratings included, or widens it again.
  private func myReviewsFilter(isOn: Bool) -> some View {
    Button {
      wantsOnlyMine = !isOn
    } label: {
      Text("My Reviews", bundle: .module)
        .font(.footnote.weight(.semibold))
        .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
    }
    .buttonStyle(.plain)
    .sensoryFeedback(.selection, trigger: isOn)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}

/// Says that the reviews didn't load, beside a button to ask for them again.
private struct PlaceReviewsRetryRow: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  var body: some View {
    HStack {
      Text("Couldn’t load reviews.", bundle: .module)
        .foregroundStyle(.secondary)
      Spacer()
      Button(String(localized: "Try Again", bundle: .module)) {
        Task { await viewModel.loadReviews(for: place, sort: nil) }
      }
    }
    .font(.subheadline)
  }
}

/// "Tap to Rate" over five stars, then a button to write a review. Tapping a star posts that rating
/// at once, without a word, and tapping another changes it. For a user who only wrote a review, which
/// can't be changed, the stars show its rating and can't be tapped.
private struct PlaceRateControls: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  /// Opens the form, which the page presents: these controls can go away while it is open.
  let onWrite: () -> Void

  /// The stars just tapped, until the server has them.
  @State private var pendingRating: Int?
  @State private var errorMessage: String?

  var body: some View {
    let reviews = viewModel.reviews(for: place)
    VStack(spacing: 10) {
      let given = reviews.changeableRating ?? reviews.mine.first
      Group {
        if given == nil {
          Text("Tap to Rate", bundle: .module)
        } else {
          Text("Your Rating", bundle: .module)
        }
      }
      .font(.footnote.weight(.semibold))
      .foregroundStyle(.secondary)

      if let given, !given.isOnlyStars {
        StarRatingPicker(rating: .constant(given.rating), size: 26)
          .allowsHitTesting(false)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text("Your Rating", bundle: .module))
          .accessibilityValue(Text("\(given.rating) out of 5 stars", bundle: .module))
      } else {
        StarRatingPicker(
          rating: Binding(get: { pendingRating ?? given?.rating ?? 0 }, set: { rate($0) }),
          size: 26,
          isAdjustable: false
        )
        .allowsHitTesting(pendingRating == nil)
      }

      if reviews.canWriteAnother {
        Button {
          onWrite()
        } label: {
          Label(String(localized: "Write a Review", bundle: .module), systemImage: "square.and.pencil")
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.primary)
        .disabled(pendingRating != nil)
        .padding(.top, 6)
      }
    }
    .frame(maxWidth: .infinity)
    .reviewErrorAlert($errorMessage)
  }

  private func rate(_ rating: Int) {
    guard pendingRating == nil else { return }
    pendingRating = rating
    Task {
      do {
        try await viewModel.rate(place, stars: rating)
      } catch {
        errorMessage = error.localizedDescription
      }
      pendingRating = nil
    }
  }
}

private extension View {
  func reviewComposeSheet(
    isPresented: Binding<Bool>, place: CampusPlace, viewModel: CampusMapViewModelProtocol
  ) -> some View {
    modifier(ReviewComposeSheet(isPresented: isPresented, place: place, viewModel: viewModel))
  }
}

private struct ReviewComposeSheet: ViewModifier {
  @Binding var isPresented: Bool
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  @Environment(\.isDraftingReview) private var isDraftingReview

  func body(content: Content) -> some View {
    content.sheet(isPresented: $isPresented, onDismiss: { isDraftingReview.wrappedValue = false }) {
      PlaceReviewComposeView(place: place, viewModel: viewModel)
    }
  }
}

extension View {
  /// Says why a review couldn't be posted or deleted.
  func reviewErrorAlert(_ message: Binding<String?>) -> some View {
    alert(
      String(localized: "Something went wrong.", bundle: .module),
      isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
    ) {
      Button(String(localized: "OK", bundle: .module), role: .cancel) {}
    } message: {
      Text(message.wrappedValue ?? "")
    }
  }
}

/// The big average over "out of 5", beside a bar for each number of stars, five at the top, with
/// the number of ratings under the bars.
private struct RatingBreakdown: View {
  let summary: PlaceRatingSummary

  var body: some View {
    HStack(alignment: .top, spacing: 20) {
      VStack(spacing: 0) {
        Text(summary.average, format: .number.precision(.fractionLength(1)))
          .font(.system(size: 60, weight: .bold, design: .rounded))
        Text("out of 5", bundle: .module)
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.secondary)
      }

      VStack(alignment: .trailing, spacing: 6) {
        Grid(alignment: .trailing, horizontalSpacing: 6, verticalSpacing: 3) {
          ForEach((1...5).reversed(), id: \.self) { stars in
            GridRow {
              HStack(spacing: 1) {
                ForEach(0..<stars, id: \.self) { _ in
                  Image(systemName: "star.fill")
                }
              }
              .font(.system(size: 6))
              .foregroundStyle(.secondary)

              ProgressView(value: Double(summary.distribution[stars - 1]), total: Double(summary.count))
                .tint(.primary)
                .scaleEffect(y: 0.6)
            }
          }
        }
        .accessibilityHidden(true)

        Text("\(summary.count) Ratings", bundle: .module)
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .padding(.top, 14)
    }
    .frame(maxWidth: .infinity)
  }
}

/// One review as the App Store shows one: who wrote it in bold, their stars and when, then what
/// they wrote, any photos they attached and the upvote button. The user's own is tagged and can be
/// deleted, anyone else's reported.
private struct PlaceReviewCard: View {
  let review: PlaceReview
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  /// How many lines of the text to show; nil for all of it.
  let lineLimit: Int?

  @State private var showsDeleteConfirmation = false
  @State private var isDeleting = false
  @State private var deleteError: String?
  /// What came of reporting the review, to tell the user.
  @State private var reportResult: ReportResult?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(review.authorName)
            .font(.subheadline.weight(.semibold))
          if review.isMine {
            Text("My Review", bundle: .module)
              .font(.caption2.weight(.semibold))
              .foregroundStyle(.tint)
              .padding(.horizontal, 7)
              .padding(.vertical, 2)
              .background(.tint.opacity(0.15), in: .capsule)
              .fixedSize()
          }
          Spacer()
          moreMenu
        }
        HStack(spacing: 6) {
          StarRatingView(rating: Double(review.rating))
            .font(.caption2)
          if let createdAt = review.createdAt {
            Text(createdAt, format: .relative(presentation: .named))
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
      }

      if !review.text.isEmpty {
        Text(review.text)
          .font(.subheadline)
          .lineLimit(lineLimit)
          .fixedSize(horizontal: false, vertical: true)
      }

      if !review.photos.isEmpty {
        // More than fit across the card scroll.
        ScrollView(.horizontal) {
          HStack(spacing: 6) {
            ForEach(review.photos) { photo in
              PlacePhotoView(photo: photo, category: place.category)
                .frame(width: 84, height: 84)
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
            }
          }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
      }

      Spacer(minLength: 0)

      Button {
        Task { await viewModel.toggleUpvote(review) }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: review.isUpvoted ? "arrowshape.up.fill" : "arrowshape.up")
          Text(review.upvotes, format: .number)
            .contentTransition(.numericText(countsDown: true))
        }
      }
      .tint(review.isUpvoted ? Color.upvote : .primary)
      .buttonStyle(.glass)
      .animation(.spring, value: review.isUpvoted)
      .sensoryFeedback(.selection, trigger: review.isUpvoted)
      .frame(maxWidth: .infinity, alignment: .trailing)
      .accessibilityLabel(Text("Upvote", bundle: .module))
      .accessibilityValue(Text(review.upvotes, format: .number))
      .accessibilityAddTraits(review.isUpvoted ? .isSelected : [])
    }
    // Fill the row's height so every card is as tall as the tallest.
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(16)
    .background(.fill.quaternary, in: .rect(cornerRadius: 20, style: .continuous))
    .alert(
      reportResult?.title ?? "",
      isPresented: Binding(get: { reportResult != nil }, set: { if !$0 { reportResult = nil } }),
      presenting: reportResult
    ) { _ in
      Button(String(localized: "OK", bundle: .module), role: .cancel) {}
    } message: { result in
      Text(result.message)
    }
  }

  private func delete() {
    isDeleting = true
    Task {
      do {
        try await viewModel.deleteReview(review, for: place)
      } catch {
        deleteError = error.localizedDescription
      }
      isDeleting = false
    }
  }

  private var moreMenu: some View {
    Menu {
      if review.isMine {
        Button(String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) {
          showsDeleteConfirmation = true
        }
        // The dots' grey would reach the icon, and leave only the title red.
        .tint(nil)
      } else {
        Menu(String(localized: "Report", bundle: .module), systemImage: "exclamationmark.triangle.fill") {
          ForEach(FeedReportType.allCases) { reason in
            Button(reason.description) {
              report(for: reason)
            }
          }
        }
      }
    } label: {
      Label(String(localized: "More", bundle: .module), systemImage: "ellipsis")
        .labelStyle(.iconOnly)
        .font(.subheadline)
        .padding(12)
        .contentShape(.rect)
    }
    .tint(.secondary)
    // Room to tap without making the row any taller or the dots sit further in.
    .padding(-12)
    .disabled(isDeleting)
    .confirmationDialog(
      String(localized: "Delete Review", bundle: .module),
      isPresented: $showsDeleteConfirmation,
      titleVisibility: .visible
    ) {
      Button(String(localized: "Delete", bundle: .module), role: .destructive) {
        delete()
      }
      Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
    } message: {
      Text("Your rating, review, and attached photos will be removed.", bundle: .module)
    }
    .reviewErrorAlert($deleteError)
  }

  private func report(for reason: FeedReportType) {
    Task {
      do {
        try await viewModel.reportReview(review, reason: reason)
        reportResult = ReportResult(
          title: String(localized: "Report Submitted", bundle: .module),
          message: String(localized: "Your report has been submitted successfully.", bundle: .module)
        )
      } catch {
        reportResult = ReportResult(
          title: String(localized: "Unable to submit report.", bundle: .module),
          message: error.localizedDescription
        )
      }
    }
  }

  private struct ReportResult {
    let title: String
    let message: String
  }
}

extension CampusPlaceCategory {
  /// Stops, gates and car parks are passed through, not reviewed.
  var acceptsReviews: Bool {
    switch self {
    case .olevStop, .gate, .parking: false
    default: true
    }
  }
}
