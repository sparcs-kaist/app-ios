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
	let lectures: [Lecture]?
	var activities: [TimetableActivity]?
	var selectedLecture: ((LectureItem) -> Void)?
	/// Lectures the user takes too, tagged on a friend's timetable.
	var sharedLectureIDs: Set<Int> = []
	
	var body: some View {
		// Set, as the default leaves more room under text than over it, so rows sat off-centre between
		// their dividers.
		VStack(alignment: .leading, spacing: 10) {
			Text("\(lectures?.count ?? 0) Lectures", bundle: .module)
				.font(.title3)
				.fontWeight(.bold)
			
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
