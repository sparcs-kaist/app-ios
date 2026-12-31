//
//  PlaceReviewViews.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 14/11/2026.
//

import SwiftUI
import BuddyDomain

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

  var body: some View {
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
      }
    }
    .sensoryFeedback(.selection, trigger: rating)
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
        if reviews.phase != .failed {
          PlaceRateControls(place: place, viewModel: viewModel)
            .padding(.top, 4)
            .redacted(reason: isLoading ? .placeholder : [])
            .disabled(isLoading)
            .accessibilityHidden(isLoading)
        }
      }
      .animation(.snappy, value: reviews.listed.map(\.id))
      .sheet(isPresented: $showsAllReviews) {
        PlaceReviewsView(place: place, viewModel: viewModel)
      }
    }
  }

  /// The title, with a chevron that opens every review once there are some to open.
  @ViewBuilder
  private var header: some View {
    let title = Text("Ratings & Reviews", bundle: .module)
      .font(.title3.weight(.bold))

    if reviews.listed.isEmpty {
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
/// in the order picked from the menu.
struct PlaceReviewsView: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  @Environment(\.dismiss) private var dismiss

  private var sort: Binding<PlaceReviewSort> {
    Binding(
      get: { viewModel.reviews(for: place).sort },
      set: { sort in Task { await viewModel.loadReviews(for: place, sort: sort) } }
    )
  }

  var body: some View {
    let reviews = viewModel.reviews(for: place)
    NavigationStack {
      ScrollView {
        VStack(spacing: 16) {
          if let summary = reviews.summary {
            RatingBreakdown(summary: summary)
            Divider()
          }

          if reviews.phase == .loaded {
            PlaceRateControls(place: place, viewModel: viewModel)
          }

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
          .frame(maxWidth: .infinity, alignment: .trailing)

          if reviews.phase == .failed {
            PlaceReviewsRetryRow(place: place, viewModel: viewModel)
          }

          LazyVStack(spacing: 12) {
            ForEach(reviews.listed) { review in
              PlaceReviewCard(review: review, place: place, viewModel: viewModel, lineLimit: nil)
            }
            if let cursor = reviews.nextCursor {
              ProgressView()
                .padding()
                .task(id: cursor) {
                  // Not tied to this row, which goes away as soon as the page is asked for.
                  Task { await viewModel.loadMoreReviews(for: place) }
                }
            }
          }
          .animation(.snappy, value: reviews.listed.map(\.id))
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

/// "Tap to Rate" over five stars, then the button that opens the sheet for writing a review. Both
/// are about the user's latest review of the place, if they have one: tapping a star changes its
/// rating there and then, keeping its words and photos.
private struct PlaceRateControls: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  @State private var composing: Composing?
  /// The stars just tapped, until the server has them.
  @State private var pendingRating: Int?
  @State private var errorMessage: String?

  private var mine: [PlaceReview] {
    viewModel.reviews(for: place).mine
  }

  var body: some View {
    let latest = mine.first
    VStack(spacing: 10) {
      Text("Tap to Rate", bundle: .module)
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)

      StarRatingPicker(
        rating: Binding(get: { pendingRating ?? latest?.rating ?? 0 }, set: { rate($0, latest) }),
        size: 26
      )
      .disabled(pendingRating != nil)
      .padding(.bottom, 6)

      composeButton(
        latest?.isWritten == true
          ? String(localized: "Edit Your Review", bundle: .module)
          : String(localized: "Write a Review", bundle: .module),
        systemImage: "square.and.pencil"
      ) {
        composing = Composing(review: latest)
      }

      if let latest, latest.isWritten, mine.count < PlaceReviews.limitPerUser {
        composeButton(String(localized: "Write Another Review", bundle: .module), systemImage: "plus") {
          composing = Composing(review: nil)
        }
      }
    }
    .frame(maxWidth: .infinity)
    .sheet(item: $composing) { composing in
      PlaceReviewComposeView(place: place, viewModel: viewModel, review: composing.review)
    }
    .reviewErrorAlert($errorMessage)
  }

  private func composeButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(title, systemImage: systemImage)
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
    .buttonStyle(.bordered)
    .buttonBorderShape(.capsule)
    .tint(.primary)
    // The latest review may be about to change.
    .disabled(pendingRating != nil)
  }

  private func rate(_ rating: Int, _ latest: PlaceReview?) {
    guard pendingRating == nil, rating != latest?.rating else { return }
    pendingRating = rating
    Task {
      do {
        try await viewModel.writeReview(
          for: place, replacing: latest, rating: rating, text: latest?.text ?? "", photos: latest?.photos ?? []
        )
      } catch {
        errorMessage = error.localizedDescription
      }
      pendingRating = nil
    }
  }

  private struct Composing: Identifiable {
    /// The one to edit; nil to write a new one.
    let review: PlaceReview?
    let id = UUID()
  }
}

extension View {
  /// Says why a review couldn't be saved or deleted.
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
/// they wrote, any photos they attached and the upvote button.
private struct PlaceReviewCard: View {
  let review: PlaceReview
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  /// How many lines of the text to show; nil for all of it.
  let lineLimit: Int?

  @State private var isEditing = false

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(review.authorName)
            .font(.subheadline.weight(.semibold))
          Spacer()
          if review.isMine {
            Button(String(localized: "Edit", bundle: .module)) {
              isEditing = true
            }
            .font(.subheadline)
          }
        }
        HStack(spacing: 6) {
          StarRatingView(rating: Double(review.rating))
            .font(.caption2)
          Text(review.createdAt, format: .relative(presentation: .named))
            .font(.caption)
            .foregroundStyle(.secondary)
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
          Image(systemName: review.isUpvoted ? "heart.fill" : "heart")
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
    .sheet(isPresented: $isEditing) {
      PlaceReviewComposeView(place: place, viewModel: viewModel, review: review)
    }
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
