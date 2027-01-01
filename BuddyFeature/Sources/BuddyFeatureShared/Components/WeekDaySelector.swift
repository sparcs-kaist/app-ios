//
//  WeekDaySelector.swift
//  soap
//
//  Created by Soongyu Kwon on 11/07/2025.
//

import Foundation
import SwiftUI
import BuddyDomain

public struct WeekDaySelector: View {
  @Binding var selectedDate: Date
  let week: [Date]
  let calendar: Calendar
  let emptyDays: Set<Date>
  let emptyDayLabel: String
  var select: ((Date) -> Void)?

  @Environment(\.colorScheme) private var colorScheme

  /// - Parameters:
  ///   - calendar: The calendar `week` is in.
  ///   - emptyDays: Days of `week` with nothing on them, which are gray but can still be selected.
  ///   - emptyDayLabel: What VoiceOver says of those.
  public init(
    selectedDate: Binding<Date>,
    week: [Date],
    calendar: Calendar = .korea,
    emptyDays: Set<Date> = [],
    emptyDayLabel: String = "",
    select: ((Date) -> Void)? = nil
  ) {
    self._selectedDate = selectedDate
    self.week = week
    self.calendar = calendar
    self.emptyDays = emptyDays
    self.emptyDayLabel = emptyDayLabel
    self.select = select
  }

  public var body: some View {
    // Tap a day, or swipe along the week to drag the glass lens to one.
    LiquidLensSegments(
      count: week.count,
      selectedIndex: week.firstIndex { calendar.isDate(selectedDate, inSameDayAs: $0) } ?? 0,
      selectionColors: week.map(selectionColor),
      cornerRadius: 24,
      onSelect: { index in
        withAnimation(.spring(duration: 0.35, bounce: 0.2, blendDuration: 0.15)) {
          selectedDate = week[index]
          select?(week[index])
        }
      }
    ) { index, isSelected in
      dayLabel(for: week[index], isSelected: isSelected)
    }
    .padding(4)
    .contentShape(.rect(cornerRadius: 28))
    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 28))
  }

  private func dayLabel(for day: Date, isSelected: Bool) -> some View {
    let isEmpty = emptyDays.contains(day)
    let isToday = calendar.isDateInToday(day)
    let today = String(localized: "Today", bundle: .module)
    let date = day.formatted(Date.FormatStyle(timeZone: calendar.timeZone).weekday(.wide).month(.wide).day())
    return VStack(spacing: 4) {
      Text("\(calendar.component(.day, from: day))")
        .font(.title3)
        .fontWeight(.semibold)
        .fontDesign(.rounded)
        .foregroundStyle(isSelected ? selectedTextColor(for: day) : isEmpty ? Color(.tertiaryLabel) : .primary)

      Text(isToday ? today.uppercased() : weekdaySymbol(for: day))
        .font(.caption2)
        .fontWeight(isToday ? .bold : .medium)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(isSelected ? selectedTextColor(for: day) : isEmpty ? Color(.tertiaryLabel) : textColor(for: day))
    }
    .frame(minHeight: 60)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: isToday ? "\(today), \(date)" : date))
    .accessibilityValue(Text(verbatim: isEmpty ? emptyDayLabel : ""))
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }

  private func textColor(for day: Date) -> Color {
    switch calendar.component(.weekday, from: day) {
    case 1:
      return .red
    case 7:
      return .blue
    default:
      return .primary
    }
  }

  private func isWeekend(_ day: Date) -> Bool {
    let weekday = calendar.component(.weekday, from: day)
    return weekday == 1 || weekday == 7
  }

  // Solid colours for the selected day rather than `.primary`: on the selector's glass that turns
  // translucent and the pill shows grey. A weekday's pill is black, or white in dark mode with dark
  // text on it; weekends keep their red and blue.
  private func selectionColor(for day: Date) -> Color {
    isWeekend(day) ? textColor(for: day) : (colorScheme == .dark ? .white : .black)
  }

  private func selectedTextColor(for day: Date) -> Color {
    !isWeekend(day) && colorScheme == .dark ? .black : .white
  }

  private func weekdaySymbol(for date: Date) -> String {
    let weekdayIndex = calendar.component(.weekday, from: date) - 1
    // In the app's language, whichever one `calendar` is in.
    return Calendar.current.shortWeekdaySymbols[weekdayIndex].prefix(3).uppercased()
  }
}

#Preview {
  @Previewable @State var date: Date = Date()
  var week: [Date] {
    let calendar = Calendar.korea
    return (0..<7).compactMap {
      calendar.date(byAdding: .day, value: $0, to: Date())
    }
  }

  ZStack {
    Color.secondarySystemBackground
    WeekDaySelector(selectedDate: $date, week: week)
      .padding()
  }
  .ignoresSafeArea()
}
