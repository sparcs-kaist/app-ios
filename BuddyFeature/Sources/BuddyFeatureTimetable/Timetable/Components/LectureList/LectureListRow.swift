//
//  LectureListRow.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 5/9/26.
//

import SwiftUI
import BuddyDomain
import TimetableUI

struct LectureListRow: View {
	/// What the caption line under the name shows.
	enum Detail {
		/// Code, professor and location.
		case standard
		/// Code and lecture type, for grade entry, where the row shares its width with a grade button.
		case grading
	}

	let lecture: Lecture
	var detail: Detail = .standard
	/// A short tag after the name, e.g. "Retaken" in grade entry.
	var badge: String? = nil
	@Environment(\.timetableTheme) private var theme

	var body: some View {
		HStack(alignment: .center) {
			Circle()
				.frame(width: 12, height: 12)
				.foregroundStyle(theme.color(forCourseID: lecture.courseID))
			
			VStack(alignment: .leading) {
				HStack(spacing: 6) {
					Text(lecture.name)
						.font(.headline)
						.lineLimit(1)

					if let badge {
						Text(badge)
							.font(.caption2)
							.fontWeight(.semibold)
							.foregroundStyle(.secondary)
							.padding(.horizontal, 6)
							.padding(.vertical, 2)
							.background(.quaternary, in: .capsule)
							// The name truncates first; the tag always stays readable.
							.fixedSize()
					}
				}
				
				HStack {
					makeLabel(lecture.code, systemImage: "text.book.closed")
					switch detail {
					case .standard:
						makeLabel(firstKnown(lecture.professors.map(\.name)), systemImage: "person")
						makeLabel(firstKnown(lecture.classes.map(\.location)), systemImage: "mappin.and.ellipse")
					case .grading:
						makeLabel(lecture.type.displayName.localized(), systemImage: "tag")
					}
				}
				.font(.caption)
				.foregroundStyle(.secondary)
			}
			
			Spacer()
			
			if lecture.credit > 0 {
				creditLabel(Text(
					"\(lecture.credit) \(Text("CR", bundle: .module).textScale(.secondary))",
					bundle: .module
				))
			}
			
			if lecture.creditAU > 0 {
				creditLabel(Text("\(lecture.creditAU) \(Text("AU", bundle: .module).textScale(.secondary))"))
			}
		}
	}
	
	/// The first value that isn't blank, as a class without a room yet has a blank location.
	private func firstKnown(_ values: [String]) -> String {
		values.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
			?? String(localized: "Unknown", bundle: .module)
	}

	private func makeLabel(_ text: String, systemImage: String) -> some View {
		HStack(alignment: .center, spacing: 4) {
			Image(systemName: systemImage)
			Text(text)
				.lineLimit(1)
		}
	}
	
	private func creditLabel(_ text: Text) -> some View {
		text
			.font(.title3)
			.fontDesign(.rounded)
			.lineLimit(1)
	}
}

#Preview {
	VStack(alignment: .leading, spacing: 16) {
		ForEach(Lecture.mockList.prefix(3)) { lecture in
			LectureListRow(lecture: lecture)
			// Grade entry: a 44pt grade button sits beside the row.
			HStack {
				// The first row shows the "Retaken" tag.
				LectureListRow(lecture: lecture, detail: .grading, badge: lecture.id == Lecture.mockList.first?.id ? "Retaken" : nil)
				Capsule().fill(.orange.opacity(0.15)).frame(width: 44, height: 32)
			}
			Divider()
		}
	}
	.padding()
}
