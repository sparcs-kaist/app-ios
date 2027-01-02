//
//  DDaySmallWidgetView.swift
//  BuddyUI
//
//  Created by Soongyu Kwon on 4/26/26.
//

import SwiftUI
import BuddyDomain

public struct DDaySmallWidgetView: View {
	var entry: DDayEntry
	
	public init(entry: DDayEntry) {
		self.entry = entry
	}
	
	public var body: some View {
		switch entry.type {
		case .endOfSemester(let daysLeft, _, let description):
			VStack(alignment: .leading, spacing: 2) {
				Text("Ends in", bundle: .module)
					.font(.caption)
					.fontWeight(.medium)
					.foregroundStyle(.indigo)
					.textCase(.uppercase)
				
				dayCount(daysLeft)
				
				Spacer()
				
				HStack {
					Text(description)
						.font(.callout)
						.foregroundStyle(.indigo)
						.fontWeight(.medium)
					
					Spacer()
				}
			}
		case .startOfSemester(let daysUntil, let description):
			VStack(alignment: .leading, spacing: 2) {
				Text("Starts in", bundle: .module)
					.font(.caption)
					.fontWeight(.medium)
					.foregroundStyle(.indigo)
					.textCase(.uppercase)
				
				dayCount(daysUntil)
				
				Spacer()
				
				HStack {
					Text(description)
						.font(.callout)
						.foregroundStyle(.indigo)
						.fontWeight(.medium)
					
					Spacer()
				}
			}
		case .semesterEnded(let description):
			VStack(alignment: .leading, spacing: 6) {
				Text("Ended", bundle: .module)
					.font(.caption)
					.fontWeight(.medium)
					.foregroundStyle(.indigo)
					.textCase(.uppercase)
				
				Text("Semester ended", bundle: .module)
					.font(.system(size: 28, weight: .bold))
					.fontDesign(.rounded)
					.lineLimit(2)
					.minimumScaleFactor(0.7)
				
				Spacer()
				
				HStack {
					Text(description)
						.font(.callout)
						.foregroundStyle(.indigo)
						.fontWeight(.medium)
					
					Spacer()
				}
			}
		case .signInRequired:
			signInRequiredView
		case .unavailable:
			unavailableView
		}
	}
	
	private func dayCount(_ days: Int) -> some View {
		Text("\(days) \(Text("days", bundle: .module).textScale(.secondary))")
			.font(.system(size: 48))
			.fontDesign(.rounded)
			// Three-digit counts are wider than the widget at full size.
			.lineLimit(1)
			.minimumScaleFactor(0.5)
			// Without this the 48pt height, shorter than the line, would shrink every count.
			.fixedSize(horizontal: false, vertical: true)
			.frame(height: 48)
			.offset(x: -2)
	}
	
	private var signInRequiredView: some View {
		Text("Sign in to check D-Day.", bundle: .module)
			.multilineTextAlignment(.center)
	}

	private var unavailableView: some View {
		VStack(spacing: 6) {
			Image(systemName: "exclamationmark.triangle")
				.font(.title2)

			Text("Couldn't load D-Day. Open Buddy to try again.", bundle: .module)
				.font(.footnote)
				.multilineTextAlignment(.center)
		}
		.foregroundStyle(.secondary)
	}
}
