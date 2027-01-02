//
//  TimetableLargeWidgetView.swift
//  BuddyUI
//
//  Created by Soongyu Kwon on 27/12/2025.
//

import SwiftUI
import BuddyDomain
import TimetableUI

public struct TimetableLargeWidgetView: View {
  var entry: TimetableEntry

  public init(entry: TimetableEntry) {
    self.entry = entry
  }

  public var body: some View {
    if entry.isUnavailable {
      TimetableUnavailableWidgetView(entry: entry)
    } else {
      TimetableGrid(
        selectedTimetable: entry.timetable,
        placement: .widget
      )
      .timetableTheme(entry.theme)
    }
  }
}
