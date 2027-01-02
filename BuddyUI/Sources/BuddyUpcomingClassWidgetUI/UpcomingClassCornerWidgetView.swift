//
//  UpcomingClassCornerWidgetView.swift
//  soap
//
//  Created by Soongyu Kwon on 07/10/2025.
//

import Foundation
import SwiftUI
import BuddyDomain
import WidgetKit

public struct UpcomingClassCornerWidgetView: View {
  var entry: LectureEntry

  public init(entry: LectureEntry) {
    self.entry = entry
  }

  public var body: some View {
    if let title = entry.title, let start = entry.startDate {
      Text(start, style: .time)
        .widgetCurvesContent()
        .widgetLabel(title)
    } else if entry.signInRequired {
      signInRequiredView
    } else if entry.loadFailed {
      loadFailedView
    } else {
      emptyView
    }
  }

  var signInRequiredView: some View {
    Text("")
      .widgetCurvesContent()
      .widgetLabel(String(localized: "Sign in Required", bundle: .module))
  }

  var loadFailedView: some View {
    Text("")
      .widgetCurvesContent()
      .widgetLabel(String(localized: "Couldn't load classes", bundle: .module))
  }

  var emptyView: some View {
    Text("")
      .widgetCurvesContent()
      .widgetLabel(String(localized: "No more classes", bundle: .module))
  }
}
