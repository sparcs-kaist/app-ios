
//
//  BuddyTimetableWidget.swift
//  soap
//
//  Created by Soongyu Kwon on 27/12/2025.
//

import WidgetKit
import SwiftUI
import BuddyDomain
import BuddyDataCore
import BuddyTimetableWidgetUI

struct TimetableProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> TimetableEntry {
    TimetableEntry(
      date: Date(),
      timetable: nil,
      signInRequired: false,
      relevance: .init(score: 50)
    )
  }

  func snapshot(for configuration: TimetableConfigurationIntent, in context: Context) async -> TimetableEntry {
    await entry(for: configuration)
  }

  func timeline(for configuration: TimetableConfigurationIntent, in context: Context) async -> Timeline<TimetableEntry> {
    let entry = await entry(for: configuration)
    // Sooner when there is nothing to show yet.
    let minutes: TimeInterval = entry.timetable == nil ? 30 : 60
    return Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(60 * minutes)))
  }

  private func entry(for configuration: TimetableConfigurationIntent) async -> TimetableEntry {
    let now = Date()
    let theme = TimetableThemeStore().resolvedTheme(id: configuration.theme?.id)

    switch await WidgetTimetableLoader.load(for: configuration) {
    case .loaded(let timetable):
      return TimetableEntry(
        date: now, timetable: timetable, signInRequired: false, relevance: .init(score: 100), theme: theme
      )
    case .signInRequired:
      return TimetableEntry(
        date: now, timetable: nil, signInRequired: true, relevance: .init(score: 10), theme: theme
      )
    case .unavailable:
      return TimetableEntry(
        date: now, timetable: nil, signInRequired: false, loadFailed: true, relevance: .init(score: 10), theme: theme
      )
    }
  }
}

struct BuddyTimetableWidgetEntryView: View {
  @Environment(\.widgetFamily) private var family
  var entry: TimetableProvider.Entry

  var body: some View {
    Group {
      switch family {
      case .systemSmall:
        TimetableSmallWidgetView(entry: entry)
			case .systemLarge, .systemExtraLargePortrait:
        TimetableLargeWidgetView(entry: entry)
      default:
        Text("Not supported")
      }
    }
    .widgetURL(URL(string: "sparcsapp://timetable"))
  }
}

struct BuddyTimetableWidget: Widget {
  let kind: String = "BuddyTimetableWidget"

  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: kind, intent: TimetableConfigurationIntent.self, provider: TimetableProvider()) { entry in
      BuddyTimetableWidgetEntryView(entry: entry)
        .containerBackground(for: .widget) {
          // A theme that opts into a background replaces the system fill.
          if let background = entry.theme.backgroundColor {
            background
          } else {
            Rectangle().fill(.fill.tertiary)
          }
        }
    }
		.supportedFamilies({
			if #available(iOS 27.0, *) {
				return [.systemSmall, .systemLarge, .systemExtraLargePortrait]
			}
			return [.systemSmall, .systemLarge]
		}())

    .configurationDisplayName("Timetable")
    .description("Keep track of your classes.")
  }
}

#if DEBUG
#Preview(as: .systemLarge) {
  BuddyTimetableWidget()
} timeline: {
  let timetables = Timetable.mockList
  for timetable in timetables {
    TimetableEntry(
      date: Date(),
      timetable: timetable,
      signInRequired: false,
      relevance: .init(score: 50)
    )
  }

  TimetableEntry(date: Date(), timetable: nil, signInRequired: false, relevance: .init(score: 50))
  TimetableEntry(date: Date(), timetable: nil, signInRequired: true, relevance: .init(score: 50))
  TimetableEntry(date: Date(), timetable: nil, signInRequired: false, loadFailed: true, relevance: .init(score: 50))
}

#Preview(as: .systemSmall) {
  BuddyTimetableWidget()
} timeline: {
  for timetable in Timetable.mockList {
    TimetableEntry(
      date: Date(),
      timetable: timetable,
      signInRequired: false,
      relevance: .init(score: 50)
    )
  }

  // Themed backgrounds: labels and empty columns must still read over them.
  for background in ["1E3A5F", "F4D35E"] {
    TimetableEntry(
      date: Date(),
      timetable: Timetable.mockList[0],
      signInRequired: false,
      relevance: .init(score: 50),
      theme: TimetableTheme(
        id: "preview-\(background)",
        name: "Preview",
        hexColors: TimetableTheme.default.hexColors,
        textColorHex: TimetableTheme.default.textColorHex,
        backgroundColorHex: background
      )
    )
  }
}
#endif
