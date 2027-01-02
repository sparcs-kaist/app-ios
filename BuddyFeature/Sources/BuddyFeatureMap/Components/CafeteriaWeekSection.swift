//
//  CafeteriaWeekSection.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// A cafeteria's menus for today and the six days after it, one day at a time.
struct CafeteriaWeekSection: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol

  /// Nil for today, which it then stays on past midnight.
  @State private var selection: Date?
  @State private var attempt = 0

  private static let dayChange = Animation.spring(duration: 0.45, bounce: 0.3)

  var body: some View {
    TimelineView(.everyMinute) { context in
      let days = viewModel.cafeteriaWeek(for: place, from: context.date)
      if let day = days.first(where: { $0.date == selection }) ?? days.first, let today = days.first {
        PlaceDetailSection(title: String(localized: "Menu", bundle: .module)) {
          VStack(alignment: .leading, spacing: 18) {
            WeekDaySelector(
              selectedDate: Binding {
                day.date
              } set: { date in
                withAnimation(Self.dayChange) { selection = date == today.date ? nil : date }
              },
              week: days.map(\.date),
              calendar: .kaist,
              emptyDays: Set(days.filter(\.isEmpty).map(\.date)),
              emptyDayLabel: String(localized: "No Menu", bundle: .module)
            )
            content(of: day)
              // Another day's menu comes in as a whole, rather than each of its dishes moving into place.
              .id(day.date)
              .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
          }
        }
        .task(id: Request(today: today.date, attempt: attempt)) { await viewModel.loadCafeteriaWeek() }
      }
    }
    .tint(.indigo)
  }

  private struct Request: Hashable {
    let today: Date
    let attempt: Int
  }

  @ViewBuilder
  private func content(of day: CafeteriaDay) -> some View {
    switch day.menu {
    case .loading:
      ProgressView()
        .frame(maxWidth: .infinity, minHeight: 120)
    case .failed:
      VStack(spacing: 8) {
        Text("Couldn’t load the menu.", bundle: .module)
          .foregroundStyle(.secondary)
        Button {
          attempt += 1
        } label: {
          Text("Try Again", bundle: .module)
            .fontWeight(.semibold)
        }
      }
      .font(.subheadline)
      .frame(maxWidth: .infinity, minHeight: 120)
    case .loaded(let menu?):
      CafeteriaMenuView(menu: menu)
    case .loaded(nil):
      VStack(spacing: 4) {
        Text("No Menu", bundle: .module)
          .font(.headline)
        Text("It isn’t posted yet, or the cafeteria is closed.", bundle: .module)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity, minHeight: 120)
      .accessibilityElement(children: .combine)
    }
  }
}
