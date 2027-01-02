//
//  TaxiRoomWeekList.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 03/07/2025.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// A single day's worth of taxi rooms, carrying a stable identity for `ForEach`.
struct TaxiDaySection: Identifiable {
  /// Used as the scroll target id.
  let id: String
  let title: String
  let rooms: [TaxiRoom]
}

extension Date {
  /// Names this day among the list's sections, which reach past the week, where weekdays repeat.
  var taxiDayID: String {
    let day = Calendar.korea.dateComponents([.year, .month, .day], from: self)
    return "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)"
  }
}

/// The loaded taxi-room list, filtered by the selected route and grouped by day: the week in the
/// day selector, then any later days with rides, which can be created two weeks ahead. Shows an
/// empty-result state when nothing matches.
struct TaxiRoomWeekList: View {
  let week: [Date]
  let source: TaxiLocation?
  let destination: TaxiLocation?
  let emptyDescription: String
  let onSelectRoom: (TaxiRoom) -> Void
  let onCreateRoom: () -> Void
  let onClearSelection: () -> Void

  /// Route-filtered rooms grouped by day, computed once per input change rather
  /// than filtered inline inside `ForEach` on every body evaluation.
  let sections: [TaxiDaySection]

  init(
    rooms: [TaxiRoom],
    week: [Date],
    source: TaxiLocation?,
    destination: TaxiLocation?,
    emptyDescription: String,
    onSelectRoom: @escaping (TaxiRoom) -> Void,
    onCreateRoom: @escaping () -> Void,
    onClearSelection: @escaping () -> Void
  ) {
    self.week = week
    self.source = source
    self.destination = destination
    self.emptyDescription = emptyDescription
    self.onSelectRoom = onSelectRoom
    self.onCreateRoom = onCreateRoom
    self.onClearSelection = onClearSelection

    let calendar = Calendar.korea
    let filteredRooms: [TaxiRoom] = rooms.filter { room in
      let matchesSource = source == nil || room.source.id == source?.id
      let matchesDestination = destination == nil || room.destination.id == destination?.id
      return matchesSource && matchesDestination
    }

    let today = calendar.startOfDay(for: week.first ?? Date())
    self.sections = Dictionary(grouping: filteredRooms) { calendar.startOfDay(for: $0.departAt) }
      .filter { $0.key >= today }
      .sorted { $0.key < $1.key }
      .map { day, rooms in
        let isThisWeek = week.contains { calendar.isDate($0, inSameDayAs: day) }
        return TaxiDaySection(
          id: day.taxiDayID,
          // Past the week a weekday alone would read as this week's.
          title: isThisWeek ? day.koreaWeekdaySymbol : day.taxiDayString,
          rooms: rooms
        )
      }
  }

  var body: some View {
    Group {
      if sections.isEmpty {
        emptyResult
      } else {
        LazyVStack(spacing: 16) {
          ForEach(sections) { section in
            VStack(spacing: 12) {
              HStack(alignment: .bottom) {
                Text(section.title)
                  .font(.title3)
                  .fontWeight(.bold)
                  .accessibilityAddTraits(.isHeader)
                Spacer()
              }
              .padding(.horizontal)

              ForEach(section.rooms) { room in
                TaxiRoomCell(room: room, withOutBackground: false)
                  .padding(.horizontal)
                  .onTapGesture {
                    onSelectRoom(room)
                  }
                  .accessibilityAddTraits(.isButton)
              }
            }
            .id(section.id)
          }
        }
        // Whole days, so that the day selector can follow the one on screen.
        .scrollTargetLayout()
      }
    }
    .animation(.spring, value: source)
    .animation(.spring, value: destination)
  }

  private var emptyResult: some View {
    ContentUnavailableView(
      label: {
        Label(String(localized: "No Groups Found", bundle: .module), systemImage: "car.2.fill")
      },
      description: {
        Text(emptyDescription)
      },
      actions: {
        Button(String(localized: "Create a New Group", bundle: .module)) {
          onCreateRoom()
        }

        Button(String(localized: "Clear Selection", bundle: .module)) {
          onClearSelection()
        }
      }
    )
  }
}
