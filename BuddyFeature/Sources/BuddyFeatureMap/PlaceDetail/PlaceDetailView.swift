//
//  PlaceDetailView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import UIKit
import BuddyDomain
import BuddyFeatureShared
import Factory

struct PlaceDetailView: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  var showsDepartureEdgePeeks = false
  var onSelectPlace: ((CampusPlace) -> Void)?
  var onDirections: (() -> Void)?

  @Environment(\.openURL) private var openURL
  @State private var showsAllHours = false
  @State private var openedWebsite: URL?
  /// The way there on foot, once found.
  @State private var walk: CampusRoute?
  @Injected(\.analyticsService) private var analyticsService: AnalyticsServiceProtocol?

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      actions

      if place.category == .olevStop {
        olevSection
      } else {
        TimelineView(.everyMinute) { context in
          glanceStrip(at: context.date)
        }
        // What loads as the sheet slides in moves with it, and hours make room for themselves.
        .geometryGroup()
        .animation(.snappy, value: place.openingHours)

        // Its absence would read as a place without hours or a phone number.
        if viewModel.hasFailedDetails(of: place) {
          LoadFailedNote(String(localized: "Couldn’t load this place’s details.", bundle: .module)) {
            await viewModel.loadDetails(for: place)
          }
        }
      }
      if place.cafeteriaID != nil {
        CafeteriaWeekSection(place: place, viewModel: viewModel)
          .id(place.id)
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
      if place.openingHours != nil || place.hoursNote != nil {
        // The day and the status change while the sheet is open.
        TimelineView(.everyMinute) { context in
          hoursSection(at: context.date)
        }
      }
      details

      PlaceReviewsSection(place: place, viewModel: viewModel)

      secondaryActions
    }
    .task(id: WalkRequest(placeID: place.id, area: viewModel.currentArea)) {
      let end = CampusRoute.Point(place.coordinate)
      // The last one stays until the user's move has changed it.
      if walk?.end != end { walk = nil }
      guard let start = viewModel.currentLocation?.coordinate else { return }
      let found = try? await viewModel.walk(from: CampusRoute.Point(start), to: end)
      if !Task.isCancelled { walk = found }
    }
    .task(id: place.id) {
      if place.category.acceptsReviews { await viewModel.loadReviews(for: place, sort: nil) }
    }
    .safariSheet(url: $openedWebsite)
  }

  private struct WalkRequest: Equatable {
    let placeID: String
    let area: [Int]?
  }

  // MARK: - Actions

  private var actions: some View {
    // As the crow flies until the way there is known.
    let distance = viewModel.distance(to: place).map { walk?.distance ?? $0 }

    return HStack(spacing: 8) {
      Button {
        onDirections?()
      } label: {
        HStack(spacing: 10) {
          Image(systemName: "figure.walk")
            .font(.title2)
          VStack(alignment: .leading, spacing: 2) {
            Text("Directions", bundle: .module)
              .font(.headline)
              .lineLimit(1)
              .minimumScaleFactor(0.85)
            if let distance {
              Text("\(distance.distanceText) · \(walk?.minutes ?? distance.walkingMinutes) min", bundle: .module)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
          }
          Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 14)
      }
      .buttonStyle(PlaceActionButtonStyle(isProminent: true))

      // There from the start, greyed out until the place turns out to have them: coming in as the
      // sheet opens, they would squeeze Directions every time.
      if place.category.hasContacts || place.phoneURL != nil || place.website != nil {
        contactButton(
          title: String(localized: "Call", bundle: .module), systemImage: "phone.fill",
          isAvailable: place.phoneURL != nil
        ) {
          guard let url = place.phoneURL else { return }
          analyticsService?.logEvent(CampusMapViewEvent.phoneTapped)
          openURL(url)
        }
        contactButton(
          title: String(localized: "Website", bundle: .module), systemImage: "safari.fill",
          isAvailable: place.website != nil
        ) {
          if let website = place.website { open(website) }
        }
      }
    }
  }

  private func open(_ website: URL) {
    analyticsService?.logEvent(CampusMapViewEvent.websiteOpened)
    openedWebsite = website
  }

  private func contactButton(
    title: String, systemImage: String, isAvailable: Bool, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      actionLabel(title: title, systemImage: systemImage)
        .opacity(isAvailable ? 1 : 0.3)
        .grayscale(isAvailable ? 0 : 1)
        .animation(.smooth(duration: 0.2), value: isAvailable)
    }
    .buttonStyle(PlaceActionButtonStyle())
    .disabled(!isAvailable)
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

  private var secondaryActions: some View {
    VStack(spacing: 10) {
      if let url = place.mapsURL {
        Link(destination: url) {
          secondaryActionLabel(title: String(localized: "Open in Maps", bundle: .module), systemImage: "map")
        }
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
          items
        }
        .padding(.vertical, 4)
      }
    }
  }

  /// How many of the ratings are good ones, with a dash for a place that has none. Greyed out
  /// until they are here, at the size they will most likely be.
  private var ratingGlanceItem: some View {
    let reviews = viewModel.reviews(for: place)
    let summary = reviews.summary
    let isLoading = !reviews.isSummaryKnown && reviews.phase == .loading
    let title = reviews.isSummaryKnown || isLoading
      ? String(localized: "\(summary?.count ?? 0) Ratings", bundle: .module)
      : String(localized: "Rating", bundle: .module)
    return glanceItem(title: title) {
      HStack(spacing: 3) {
        Image(systemName: "hand.thumbsup.fill")
          .font(.caption)
        if let summary {
          Text(summary.positiveShare, format: .percent.precision(.fractionLength(0)))
        } else {
          Text(verbatim: "–")
        }
      }
      .foregroundStyle(summary == nil ? .secondary : .primary)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        summary.map { Text("\(Int(($0.positiveShare * 100).rounded()))% positive", bundle: .module) } ?? Text(verbatim: "–")
      )
    }
    .redacted(reason: isLoading ? .placeholder : [])
    .accessibilityHidden(isLoading)
  }

  @ViewBuilder
  private func glanceItems(at date: Date) -> some View {
    if let status = viewModel.openingStatus(of: place, at: date) {
      glanceItem(title: String(localized: "Hours", bundle: .module)) {
        Text(status.title).foregroundStyle(status.tint)
      }
    }

    if let code = viewModel.buildingCode(of: place) {
      glanceItem(title: String(localized: "Code", bundle: .module)) {
        Text(code)
      }
    }

    if place.category.acceptsReviews {
      ratingGlanceItem
    }

    if let menu = viewModel.cafeteriaMenu(for: place), let prices = menu.meals.flatMap(\.courses).compactMap(\.price).min() {
      glanceItem(title: String(localized: "From", bundle: .module)) {
        Text(prices.wonText)
      }
    } else if let menu = viewModel.restaurantMenu(for: place), let price = menu.sections.flatMap(\.items).map(\.price).min() {
      glanceItem(title: String(localized: "From", bundle: .module)) {
        Text(price.wonText)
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
        .minimumScaleFactor(0.75)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 6)
    .accessibilityElement(children: .combine)
  }

  // MARK: - Sections

  @ViewBuilder
  private var olevSection: some View {
    switch viewModel.olevTimetableState {
    case .loading:
      ProgressView()
        .frame(maxWidth: .infinity, minHeight: 120)
    case .failed:
      // An empty timetable would read as no buses running.
      LoadFailedNote(String(localized: "Couldn’t load OLEV departures.", bundle: .module)) {
        await viewModel.loadOLEVTimetable()
      }
    case .loaded:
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

  private func hoursSection(at date: Date) -> some View {
    PlaceDetailSection(title: String(localized: "Hours", bundle: .module)) {
      VStack(alignment: .leading, spacing: 12) {
        if let hours = place.openingHours {
          Button {
            withAnimation(.snappy) { showsAllHours.toggle() }
          } label: {
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                // As the strip at the top says: a cafeteria goes by its meals.
                OpeningStatusText(status: viewModel.openingStatus(of: place, at: date) ?? hours.status(at: date))
                // Once open, the rows say so themselves.
                if !showsAllHours, let notice = hours.specialHoursNotice(at: date) {
                  Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }
              }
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
            WeeklyHoursView(hours: hours, date: date)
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

  @ViewBuilder
  private var details: some View {
    let building = viewModel.building(of: place)
    if building != nil || place.phoneURL != nil || place.website != nil {
      PlaceDetailSection(title: String(localized: "Details", bundle: .module)) {
        DividedRows {
          if let phoneNumber = place.phoneNumber, let url = place.phoneURL {
            Button {
              analyticsService?.logEvent(CampusMapViewEvent.phoneTapped)
              openURL(url)
            } label: {
              detailRow(title: String(localized: "Phone", bundle: .module), value: phoneNumber, systemImage: "phone.fill")
            }
            .contextMenu { copyButton(phoneNumber) }
          }

          if let website = place.website, let text = place.websiteText {
            Button {
              open(website)
            } label: {
              detailRow(title: String(localized: "Website", bundle: .module), value: text, systemImage: "safari.fill")
            }
            .contextMenu { copyButton(website.absoluteString) }
          }

          if let building {
            Button {
              onSelectPlace?(building)
            } label: {
              detailRow(
                title: String(localized: "Located In", bundle: .module),
                value: [building.displayName, building.code.map { "(\($0))" }].compactMap { $0 }.joined(separator: " "),
                systemImage: "building.2.fill"
              )
            }
            .disabled(onSelectPlace == nil)
          }
        }
        .buttonStyle(.plain)
      }
    }
  }

  private func copyButton(_ text: String) -> some View {
    Button {
      UIPasteboard.general.string = text
    } label: {
      Label(String(localized: "Copy", bundle: .module), systemImage: "doc.on.doc")
    }
  }

  /// What it is over its value, with the whole row to tap.
  private func detailRow(title: String, value: String, systemImage: String) -> some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.footnote)
          .foregroundStyle(.secondary)
        Text(value)
          .font(.body)
          .foregroundStyle(.indigo)
          .multilineTextAlignment(.leading)
      }
      Spacer(minLength: 0)
      Image(systemName: systemImage)
        .foregroundStyle(.indigo)
        .accessibilityHidden(true)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}

private extension CampusPlaceCategory {
  /// Whether such a place may have a phone number or a website. Stops, gates and car parks have neither.
  var hasContacts: Bool {
    switch self {
    case .olevStop, .gate, .parking, .smokingArea: false
    default: true
    }
  }
}

/// A place card's action tiles: one filled indigo for the way there, the rest grey with indigo glyphs.
private struct PlaceActionButtonStyle: ButtonStyle {
  var isProminent = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(Color.indigo))
      .padding(.vertical, 6)
      .background(
        isProminent ? AnyShapeStyle(Color.indigo.gradient) : AnyShapeStyle(.fill.tertiary),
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

/// The seven days from today on campus, today in bold. A day with other hours than usual says its date and why.
struct WeeklyHoursView: View {
  let hours: OpeningHours
  let date: Date

  var body: some View {
    let days = OpeningHours.weekAhead(from: date)

    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 6) {
      ForEach(days, id: \.self) { day in
        let special = hours.specialDay(on: day)
        let intervals = hours.intervals(on: day)
        GridRow {
          VStack(alignment: .leading, spacing: 0) {
            Text(day.campusWeekdayText)
            if special != nil {
              Text(day.campusDateText)
                .font(.footnote)
                .foregroundStyle(.orange)
            }
          }
          VStack(alignment: .leading, spacing: 0) {
            Text(
              intervals.isEmpty
                ? String(localized: "Closed", bundle: .module)
                : intervals == [.allDay]
                  ? String(localized: "Open 24 hours", bundle: .module)
                  : intervals.map { "\($0.opens.minutesAsTimeText) – \($0.closes.minutesAsTimeText)" }.joined(separator: ", ")
            )
            .foregroundStyle(intervals.isEmpty ? .secondary : .primary)
            if let special {
              Text(special.title)
                .font(.footnote)
                .foregroundStyle(.orange)
            }
          }
        }
        .fontWeight(day == days.first ? .semibold : .regular)
        .accessibilityElement(children: .combine)
      }
    }
    .font(.subheadline)
  }
}
