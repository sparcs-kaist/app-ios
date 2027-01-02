//
//  BuddyDDayWidget.swift
//  soap
//
//  Created by Soongyu Kwon on 18/04/2026.
//

import WidgetKit
import SwiftUI
import BuddyDomain
import BuddyDataCore
import BuddyDDayWidgetUI

struct DDayProvider: TimelineProvider {
	
	func placeholder(in context: Context) -> DDayEntry {
		DDayEntry(
			date: Date(),
			type: .endOfSemester(daysLeft: 0, progress: 1, description: "2026 Spring"),
			relevance: .init(score: 100)
		)
	}
	
	func getSnapshot(in context: Context, completion: @escaping (DDayEntry) -> Void) {
		Task {
			let entry = await makeEntry()
			completion(entry)
		}
	}
	
	func getTimeline(in context: Context, completion: @escaping (Timeline<DDayEntry>) -> Void) {
		Task {
			let entry = await makeEntry()
			
			// Refresh every hour to update the percentage bar
			let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
			
			let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
			completion(timeline)
		}
	}
	
	private func makeEntry() async -> DDayEntry {
		let now = Date()
		let calendar = Calendar.current
		
		let timetableService = TimetableService()
		try? await timetableService.setup()
		
		guard let timetableUseCase = timetableService.timetableUseCase,
					let semester: Semester = await timetableUseCase.getCurrentSemester() else {
#if os(watchOS)
			// The watch has no sign-in of its own, and asks for the semester without one.
			let type = DDayEntryType.unavailable
#else
			let type: DDayEntryType = TokenStorage().isSignedOut ? .signInRequired : .unavailable
#endif
			return DDayEntry(date: now, type: type, relevance: .init(score: 20))
		}
		
		let begin = semester.beginDate
		let end = semester.endDate
		let today = calendar.startOfDay(for: now)
		let beginDay = calendar.startOfDay(for: begin)
		let endDay = calendar.startOfDay(for: end)
		
		// 1. Before start of semester
		if today < beginDay {
			let daysUntil = calendar.dateComponents([.day], from: today, to: beginDay).day ?? 0
			return DDayEntry(date: now, type: .startOfSemester(daysUntil: daysUntil, description: semester.description), relevance: .init(score: 100))
		}
		
		// 2. After end of semester
		if endDay < today {
			return DDayEntry(date: now, type: .semesterEnded(description: semester.description), relevance: .init(score: 100))
		}
		
		// 3. During semester: Calculate Percentage
		let totalDuration = end.timeIntervalSince(begin)
		let elapsed = now.timeIntervalSince(begin)
		// Clamp the progress between 0.0 and 1.0
		let progress = max(0, min(1, elapsed / totalDuration))
		
		let daysLeft = calendar.dateComponents([.day], from: today, to: endDay).day ?? 0
		
		return DDayEntry(
			date: now,
			type: .endOfSemester(daysLeft: daysLeft, progress: progress, description: semester.description),
			relevance: .init(score: 100)
		)
	}
}

struct BuddyDDayWidgetEntryView: View {
	@Environment(\.widgetFamily) private var familiy
	var entry: DDayProvider.Entry

	var body: some View {
		Group {
			switch familiy {
			case .accessoryInline:
				DDayInlineWidgetView(entry: entry)
			case .accessoryCircular:
				DDayCircularWidgetView(entry: entry)
			case .accessoryRectangular:
				DDayRectangleWidgetView(entry: entry)
#if os(iOS)
			case .systemSmall:
				DDaySmallWidgetView(entry: entry)
#endif
			default:
				Text("Not supported")
			}
		}
	}
}

struct BuddyDDayWidget: Widget {
	let kind: String = "BuddyDDayWidget"
	
	var body: some WidgetConfiguration {
		StaticConfiguration(kind: kind, provider: DDayProvider()) { entry in
			BuddyDDayWidgetEntryView(entry: entry)
				.containerBackground(.fill.tertiary, for: .widget)
		}
		.supportedFamilies({
#if os(iOS)
			return [.accessoryInline, .accessoryCircular, .accessoryRectangular, .systemSmall]
#else
			return [.accessoryInline, .accessoryCircular, .accessoryRectangular]
#endif
		}())
		.configurationDisplayName("D-Day")
		.description("Track D-Day for this semester.")
	}
}

#if os(iOS)
#Preview(as: .systemSmall) {
	BuddyDDayWidget()
} timeline: {
	DDayEntry(date: Date(), type: .endOfSemester(daysLeft: 54, progress: 0.8, description: "2026 Spring"), relevance: .init(score: 100))
}
#else
#Preview(as: .accessoryRectangular) {
	BuddyDDayWidget()
} timeline: {
	DDayEntry(date: Date(), type: .endOfSemester(daysLeft: 54, progress: 0.8, description: "2026 Spring"), relevance: .init(score: 100))
}
#endif
