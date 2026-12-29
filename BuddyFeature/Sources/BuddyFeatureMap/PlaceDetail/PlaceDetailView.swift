//
//  PlaceDetailView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import MapKit
import UIKit
import BuddyDomain

struct PlaceDetailView: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  var showsHeader: Bool = true
  var showsDepartureEdgePeeks = false
  var onSelectPlace: ((CampusPlace) -> Void)?
  var onClose: (() -> Void)?

  @State private var showsAllHours = false

  private var reviews: [PlaceReview] {
    viewModel.reviews(for: place)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      if showsHeader {
        PlaceDetailHeader(place: place, onClose: onClose)
      }

      actions

      if place.category == .olevStop {
        olevSection
      } else {
        TimelineView(.everyMinute) { context in
          glanceStrip(at: context.date)
        }
      }
      if let menu = viewModel.cafeteriaMenu(for: place) {
        PlaceDetailSection(title: String(localized: "Today's Menu", bundle: .module)) {
          CafeteriaMenuView(menu: menu)
        }
      }
      if let menu = viewModel.restaurantMenu(for: place) {
        PlaceDetailSection(title: String(localized: "Menu", bundle: .module)) {
          RestaurantMenuView(menu: menu)
        }
      }

      if let summary = place.summary {
        PlaceDetailSection(title: String(localized: "About", bundle: .module)) {
          Text(summary)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      facilities
      hoursSection
      details

      PlaceReviewsSection(
        reviews: reviews,
        placeName: place.displayName,
        category: place.category,
        onUpvote: { review in viewModel.toggleUpvote(review) },
        onWrite: { rating, text, photos in
          viewModel.writeReview(for: place, rating: rating, text: text, photos: photos)
        },
        onDelete: { viewModel.deleteReview(for: place) }
      )

      secondaryActions
    }
  }

  // MARK: - Actions

  private var actions: some View {
    let distance = viewModel.distance(to: place)

    return HStack(spacing: 8) {
      Button(action: openDirections) {
        HStack(spacing: 10) {
          Image(systemName: "figure.walk")
            .font(.title2)
          VStack(alignment: .leading, spacing: 2) {
            Text("Directions", bundle: .module)
              .font(.headline)
              .lineLimit(1)
              .minimumScaleFactor(0.85)
            Text("\(distance.distanceText) · \(distance.walkingMinutes) min", bundle: .module)
              .font(.caption.weight(.medium))
              .foregroundStyle(.white.opacity(0.85))
              .lineLimit(1)
              .minimumScaleFactor(0.85)
          }
          Spacer(minLength: 4)
          Image(systemName: "arrow.up.right")
            .font(.title3.weight(.semibold))
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 14)
      }
      .buttonStyle(PlaceActionButtonStyle(isProminent: true))

      if let url = place.phoneURL {
        Link(destination: url) {
          actionLabel(title: String(localized: "Call", bundle: .module), systemImage: "phone.fill")
        }
        .buttonStyle(PlaceActionButtonStyle())
      }

      Button {
        withAnimation(.snappy) { viewModel.togglePin(place) }
      } label: {
        actionLabel(
          title: viewModel.isPinned(place)
            ? String(localized: "Unpin", bundle: .module)
            : String(localized: "Pin", bundle: .module),
          systemImage: viewModel.isPinned(place) ? "pin.fill" : "pin"
        )
      }
      .buttonStyle(PlaceActionButtonStyle())
      .sensoryFeedback(.selection, trigger: viewModel.isPinned(place))
    }
  }

  private func actionLabel(title: String, systemImage: String) -> some View {
    VStack(spacing: 2) {
      Image(systemName: systemImage)
        .font(.title3)
      Text(title)
        .font(.caption.weight(.semibold))
    }
    .frame(minWidth: 48, minHeight: 44)
    .padding(.horizontal, 6)
  }

  private func openDirections() {
    place.mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
  }

  private var secondaryActions: some View {
    VStack(spacing: 10) {
      Button {
        place.mapItem.openInMaps()
      } label: {
        secondaryActionLabel(title: String(localized: "Open in Maps", bundle: .module), systemImage: "map")
      }

      Button {
        UIPasteboard.general.string = place.shareText
      } label: {
        secondaryActionLabel(title: String(localized: "Copy Location", bundle: .module), systemImage: "doc.on.doc")
      }

      if let url = place.issueReportURL {
        Link(destination: url) {
          secondaryActionLabel(
            title: String(localized: "Report an Issue", bundle: .module),
            systemImage: "exclamationmark.bubble"
          )
        }
      }
    }
    .buttonStyle(.bordered)
    .buttonBorderShape(.roundedRectangle(radius: 14))
    .tint(.secondary)
  }

  private func secondaryActionLabel(title: String, systemImage: String) -> some View {
    Label(title, systemImage: systemImage)
      .font(.subheadline.weight(.medium))
      .frame(maxWidth: .infinity)
      .padding(.vertical, 6)
  }

  private func glanceStrip(at date: Date) -> some View {
    Group(subviews: glanceItems(at: date)) { items in
      if !items.isEmpty {
        HStack(spacing: 0) {
          ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            if index > 0 {
              Rectangle().fill(.separator).frame(width: 1)
            }
            item
          }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 4)
      }
    }
  }

  @ViewBuilder
  private func glanceItems(at date: Date) -> some View {
    if let status = viewModel.openingStatus(of: place, at: date) {
      glanceItem(title: String(localized: "Hours", bundle: .module)) {
        Text(status.title).foregroundStyle(status.tint)
      }
    }

    if let rating = PlaceRatingSummary(reviews: reviews) {
      glanceItem(title: String(localized: "\(rating.count) Ratings", bundle: .module)) {
        HStack(spacing: 3) {
          Text(rating.average, format: .number.precision(.fractionLength(1)))
          Image(systemName: "star.fill")
            .font(.caption)
            .foregroundStyle(.orange)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(rating.average, format: .number.precision(.fractionLength(1))) out of 5 stars", bundle: .module))
      }
    }

    if let menu = viewModel.cafeteriaMenu(for: place), let prices = menu.meals.flatMap(\.courses).compactMap(\.price).min() {
      glanceItem(title: String(localized: "From", bundle: .module)) {
        Text(prices.wonText)
      }
    } else if let menu = viewModel.restaurantMenu(for: place), let price = menu.sections.flatMap(\.items).map(\.price).min() {
      glanceItem(title: String(localized: "From", bundle: .module)) {
        Text(price.wonText)
      }
    } else if let code = place.code {
      glanceItem(title: String(localized: "Code", bundle: .module)) {
        Text(code)
      }
    }
  }

  private func glanceItem<Value: View>(title: String, @ViewBuilder value: () -> Value) -> some View {
    VStack(spacing: 2) {
      Text(title)
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .textCase(.uppercase)
      value()
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 6)
    .accessibilityElement(children: .combine)
  }

  // MARK: - Sections

  @ViewBuilder
  private var olevSection: some View {
    OLEVArrivalsView(
      stop: place,
      timetable: viewModel.olevTimetable,
      showsEdgePeeks: showsDepartureEdgePeeks
    )

    PlaceDetailSection(
      title: String(localized: "Stops", bundle: .module),
      trailing: AnyView(
        Text("\(viewModel.olevStops.count) stops", bundle: .module)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      )
    ) {
      OLEVRouteList(
        stops: viewModel.olevStops,
        timetable: viewModel.olevTimetable,
        currentStopID: place.id,
        onSelect: onSelectPlace
      )
    }
  }

  @ViewBuilder
  private var facilities: some View {
    let inside = viewModel.facilities(in: place)
    if !inside.isEmpty {
      PlaceDetailSection(title: String(localized: "Inside", bundle: .module)) {
        VStack(spacing: 10) {
          ForEach(inside) { facility in
            Button {
              onSelectPlace?(facility)
            } label: {
              PlaceRow(place: facility, viewModel: viewModel)
            }
            .buttonStyle(.plain)
            .disabled(onSelectPlace == nil)
            if facility.id != inside.last?.id {
              Divider().padding(.leading, 52)
            }
          }
        }
      }
    }
  }

  @ViewBuilder
  private var hoursSection: some View {
    if place.openingHours != nil || place.hoursNote != nil {
      PlaceDetailSection(title: String(localized: "Hours", bundle: .module)) {
        VStack(alignment: .leading, spacing: 12) {
          if let hours = place.openingHours {
            Button {
              withAnimation(.snappy) { showsAllHours.toggle() }
            } label: {
              HStack {
                OpeningStatusText(status: hours.status(at: .now))
                Spacer()
                Image(systemName: "chevron.down")
                  .rotationEffect(.degrees(showsAllHours ? 180 : 0))
                  .foregroundStyle(.secondary)
              }
              .frame(minHeight: 44)
              .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(
              showsAllHours ? Text("Expanded", bundle: .module) : Text("Collapsed", bundle: .module)
            )

            if showsAllHours {
              Divider()
              WeeklyHoursView(hours: hours)
            }
          }
          if let note = place.hoursNote {
            Text(note)
              .font(.footnote)
              .foregroundStyle(.secondary)
          }
        }
        .font(.subheadline)
      }
    }
  }

  @ViewBuilder
  private var details: some View {
    let building = viewModel.building(of: place)
    if building != nil || place.phoneNumber != nil {
      PlaceDetailSection(title: String(localized: "Details", bundle: .module)) {
        DividedRows {
          if let building {
            detailRow(title: String(localized: "Located In", bundle: .module)) {
              Button {
                onSelectPlace?(building)
              } label: {
                Text(verbatim: [building.displayName, building.code.map { "(\($0))" }].compactMap { $0 }.joined(separator: " "))
              }
              .disabled(onSelectPlace == nil)
            }
          }

          if let phoneNumber = place.phoneNumber {
            detailRow(title: String(localized: "Phone", bundle: .module)) {
              if let url = place.phoneURL {
                Link(phoneNumber, destination: url)
              } else {
                Text(phoneNumber)
              }
            }
          }
        }
      }
    }
  }

  private func detailRow<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
    LabeledContent {
      content()
        .multilineTextAlignment(.trailing)
    } label: {
      Text(title)
        .foregroundStyle(.secondary)
    }
    .font(.subheadline)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Name, category line and the round close/share buttons at the top of a place card.
struct PlaceDetailHeader: View {
  let place: CampusPlace
  var onClose: (() -> Void)?

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(place.displayName)
          .font(.title.weight(.bold))
          .lineLimit(2)
          .minimumScaleFactor(0.75)
        PlaceSubtitle(subtitle: place.subtitle, floor: place.displayFloor)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
      ShareLink(item: place.shareText) {
        Image(systemName: "square.and.arrow.up")
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(.secondary)
          .frame(width: 34, height: 34)
          .background(.fill.tertiary, in: .circle)
          .contentShape(.circle)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Share", bundle: .module))
      if let onClose {
        CloseButton(action: onClose)
      }
    }
  }
}

/// The round grey ✕ Apple Maps puts in a place card's corner. It is filled rather than glass: it
/// sits on the sheet, which is glass already.
struct CloseButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "xmark")
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.secondary)
        .frame(width: 34, height: 34)
        .background(.fill.tertiary, in: .circle)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Close", bundle: .module))
  }
}

/// A place card's action tiles: one filled blue for the way there, the rest grey with blue glyphs.
private struct PlaceActionButtonStyle: ButtonStyle {
  var isProminent = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(Color.blue))
      .padding(.vertical, 6)
      .background(
        isProminent ? AnyShapeStyle(Color.blue.gradient) : AnyShapeStyle(.fill.tertiary),
        in: .rect(cornerRadius: 16, style: .continuous)
      )
      .opacity(configuration.isPressed ? 0.6 : 1)
      .animation(.snappy(duration: 0.15), value: configuration.isPressed)
  }
}

/// Stacks its rows with a divider between each pair, however many of them are present.
private struct DividedRows<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Group(subviews: content) { subviews in
        ForEach(subviews) { subview in
          subview
            .padding(.vertical, 12)
          if subview.id != subviews.last?.id {
            Divider()
          }
        }
      }
    }
  }
}

/// Every day of the week, today in bold.
struct WeeklyHoursView: View {
  let hours: OpeningHours

  var body: some View {
    let calendar = Calendar.current
    let today = calendar.component(.weekday, from: .now)
    // Start the week where the user's calendar does.
    let days = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }

    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
      ForEach(days, id: \.self) { day in
        GridRow {
          Text(calendar.weekdaySymbols[day - 1])
          let intervals = hours.intervals(on: day)
          Text(
            intervals.isEmpty
              ? String(localized: "Closed", bundle: .module)
              : intervals == [.allDay]
                ? String(localized: "Open 24 hours", bundle: .module)
                : intervals.map { "\($0.opens.minutesAsTimeText) – \($0.closes.minutesAsTimeText)" }.joined(separator: ", ")
          )
          .foregroundStyle(intervals.isEmpty ? .secondary : .primary)
        }
        .fontWeight(day == today ? .semibold : .regular)
      }
    }
    .font(.subheadline)
  }
}
