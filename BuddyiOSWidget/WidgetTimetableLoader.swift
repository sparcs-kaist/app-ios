//
//  WidgetTimetableLoader.swift
//  BuddyiOSWidget
//

import BuddyDomain
import BuddyDataCore

enum WidgetTimetable {
	case loaded(Timetable)
	case signInRequired
	/// Neither the server nor the cache had it. Not to be shown as having no classes.
	case unavailable
}

/// Picks the timetable a widget shows: the configured one, or, in Mirror mode,
/// the timetable selected in Buddy (the same one Siri and the watch use).
enum WidgetTimetableLoader {
	static func load(for configuration: TimetableConfigurationIntent) async -> WidgetTimetable {
		let service = TimetableService()
		// Still configures a cache-backed use case when the token refresh fails offline.
		try? await service.setup()

		guard !TokenStorage().isSignedOut else { return .signInRequired }
		guard let useCase = service.timetableUseCase,
					let timetable = await timetable(for: configuration, useCase: useCase) else { return .unavailable }
		return .loaded(timetable)
	}

	private static func timetable(
		for configuration: TimetableConfigurationIntent,
		useCase: TimetableUseCaseBackgroundProtocol
	) async -> Timetable? {
		if !configuration.mirrorTimetable, let reference = configuration.timetable?.reference {
			switch reference {
			case .table(let id):
				return await useCase.getTable(timetableID: id)
			case .myTable(let year, let semester):
				return await useCase.getMyTable(year: year, semester: semester)
			}
		}

		if let active = await ActiveTimetableResolver(useCase: useCase).resolve(includingTitle: false) {
			return active.timetable
		}
		return await useCase.getCurrentMyTable()
	}
}
