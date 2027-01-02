//
//  TimetableUnavailableWidgetView.swift
//  BuddyUI
//

import SwiftUI
import BuddyDomain
import TimetableUI

/// Takes the grid's place when signed out or when the timetable couldn't be loaded, since an
/// empty grid would read as having no classes.
struct TimetableUnavailableWidgetView: View {
  let entry: TimetableEntry

  var body: some View {
    VStack(spacing: 6) {
      Image(systemName: entry.signInRequired ? "calendar" : "exclamationmark.triangle")
        .font(.title2)

      Group {
        if entry.signInRequired {
          Text("Sign in to Buddy to see your timetable.", bundle: .module)
        } else {
          Text("Couldn't load your timetable. Open Buddy to try again.", bundle: .module)
        }
      }
      .font(.footnote)
      .multilineTextAlignment(.center)
    }
    // The system's grey would barely show over a theme's own background.
    .foregroundStyle(entry.theme.gridLabelColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

extension TimetableEntry {
  var isUnavailable: Bool { signInRequired || loadFailed }
}
