//
//  MapSummaryCards.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import BuddyDomain

/// Category filters as a row of glass capsules floating over the map; tapping the selected one
/// clears it.
struct PlaceFilterChips: View {
  @Binding var selection: CampusPlaceFilter?
  /// The semester picked in the Timetable tab, or nil until it is known.
  let semester: Semester?

  private var filters: [CampusPlaceFilter] {
    CampusPlaceFilter.allCases.filter { $0 != .classes || semester != nil }
  }

  private func title(of filter: CampusPlaceFilter) -> String {
    if filter == .classes, let semester { return semester.description }
    return filter.title
  }

  var body: some View {
    ScrollView(.horizontal) {
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          ForEach(filters) { filter in
            let isSelected = selection == filter
            Button {
              withAnimation(.snappy) {
                selection = isSelected ? nil : filter
              }
            } label: {
              Label(title(of: filter), systemImage: filter.symbolName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            }
            .buttonStyle(.plain)
            .glassEffect(isSelected ? .regular.tint(filter.tint).interactive() : .regular.interactive(), in: .capsule)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
          }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
      }
    }
    .scrollIndicators(.hidden)
    .scrollEdgeEffectHidden(true, for: .top)
  }
}

/// A place as a glass card in the row along the bottom of the map: what it is and the one fact
/// worth knowing before walking there.
struct PlaceCarouselCard: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  /// The user's lectures there, shown in place of whether it is open.
  var lectures: [Lecture] = []

  var body: some View {
    HStack(spacing: 10) {
      PlaceIcon(place: place, size: 40)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 4) {
          Text(place.displayNameWithCode)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
          if viewModel.isPinned(place) {
            Image(systemName: "pin.fill")
              .font(.caption2)
              .foregroundStyle(.orange)
              .accessibilityLabel(Text("Pinned", bundle: .module))
          }
        }
        TimelineView(.everyMinute) { context in
          statusLine(at: context.date)
        }
        .font(.caption)
        .lineLimit(1)
      }

      Spacer(minLength: 0)
    }
    .padding(12)
    .frame(width: 216)
    .contentShape(.rect)
    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24, style: .continuous))
  }

  @ViewBuilder
  private func statusLine(at date: Date) -> some View {
    if !lectures.isEmpty {
      Text(verbatim: lectures.map(\.name).joined(separator: ", "))
        .foregroundStyle(.secondary)
    } else if place.category == .olevStop, let next = viewModel.olevTimetable.arrivals(at: place.id, around: date).next {
      Text("Next bus \(next.olevCountdownText())", bundle: .module)
        .foregroundStyle(.blue)
    } else if let status = viewModel.openingStatus(of: place, at: date) {
      HStack(spacing: 4) {
        Text(status.title)
          .foregroundStyle(status.tint)
        if let distance = viewModel.distance(to: place) {
          Text(verbatim: "·")
          Text(distance.distanceText)
        }
      }
      .foregroundStyle(.secondary)
    } else {
      Text(viewModel.distance(to: place)?.distanceText ?? place.kindTitle)
        .foregroundStyle(.secondary)
    }
  }
}
