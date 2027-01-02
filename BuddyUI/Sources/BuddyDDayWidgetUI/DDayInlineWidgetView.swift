//
//  DDayInlineWidgetView.swift
//  BuddyUI
//
//  Created by Soongyu Kwon on 20/04/2026.
//

import SwiftUI
import BuddyDomain

public struct DDayInlineWidgetView: View {
	var entry: DDayEntry
	
	public init(entry: DDayEntry) {
		self.entry = entry
	}
	
	public var body: some View {
		switch entry.type {
		case .endOfSemester(let daysLeft, _, _):
			Text("Ends in \(daysLeft) days", bundle: .module)
		case .startOfSemester(let daysUntil, _):
			Text("Starts in \(daysUntil) days", bundle: .module)
		case .semesterEnded:
			Text("Semester ended", bundle: .module)
		case .signInRequired:
			Text("Sign in Required", bundle: .module)
		case .unavailable:
			Text("Couldn't load D-Day", bundle: .module)
		}
	}
}
