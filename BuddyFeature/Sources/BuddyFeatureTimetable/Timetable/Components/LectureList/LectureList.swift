//
//  LectureList.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 5/8/26.
//

import SwiftUI
import BuddyDomain
import TimetableUI

struct LectureList: View {
	/// `nil` until they have been loaded.
	let lectures: [Lecture]?
	/// Whether missing lectures are still on their way, rather than having failed to load.
	var isLoading = false
	var activities: [TimetableActivity]?
	var selectedLecture: ((LectureItem) -> Void)?
	/// Lectures the user takes too, tagged on a friend's timetable.
	var sharedLectureIDs: Set<Int> = []
	
	var body: some View {
		// Set, as the default leaves more room under text than over it, so rows sat off-centre between
		// their dividers.
		VStack(alignment: .leading, spacing: 10) {
			if lectures != nil || isLoading {
				Text("\(lectures?.count ?? 0) Lectures", bundle: .module)
					.font(.title3)
					.fontWeight(.bold)
					.redacted(reason: lectures == nil ? .placeholder : [])
			}
			
			if let lectures, !lectures.isEmpty {
				ForEach(lectures) { lecture in
					LectureListRow(
						lecture: lecture,
						badge: sharedLectureIDs.contains(lecture.id) ? String(localized: "Shared", bundle: .module) : nil
					)
						.contentShape(.rect)
						.onTapGesture {
							guard let lectureClass = lecture.classes.first else { return }
							let item = LectureItem(lecture: lecture, lectureClass: lectureClass)
							selectedLecture?(item)
						}

					if lecture.id != lectures.last?.id {
						Divider()
							.padding(.leading, 20)
					}
				}
			} else if lectures == nil, isLoading {
				ForEach(Lecture.mockList.prefix(3)) { lecture in
					LectureListRow(lecture: lecture, badge: nil)
				}
				.redacted(reason: .placeholder)
				.accessibilityHidden(true)
			} else if lectures == nil {
				Text("Unable to load lectures.", bundle: .module)
					.foregroundStyle(.secondary)
					.padding()
					.frame(maxWidth: .infinity)
			} else {
				Text("There is no lecture for this timetable.", bundle: .module)
					.foregroundStyle(.secondary)
					.padding()
					.frame(maxWidth: .infinity)
			}
			
			if let activities, !activities.isEmpty {
				Text("Activities", bundle: .module)
					.font(.title3)
					.fontWeight(.bold)
					.padding(.top, 8)
				
				ForEach(activities) { activity in
					ActivityListRow(activity: activity)
						.contentShape(.rect)
						.activityDetailsPopover(activity)
					
					if activity.id != activities.last?.id {
						Divider()
							.padding(.leading, 20)
					}
				}
			}
		}
	}
}


#Preview {
	LectureList(lectures: Lecture.mockList, selectedLecture: nil)
}
