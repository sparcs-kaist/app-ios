//
//  UpcomingClassCircularWidgetView.swift
//  soap
//
//  Created by Soongyu Kwon on 07/10/2025.
//

import Foundation
import SwiftUI

public struct UpcomingClassCircularWidgetView: View {
  var entry: LectureEntry

  public init(entry: LectureEntry) {
    self.entry = entry
  }

  public var body: some View {
		if let start = entry.startDate, let _ = entry.title {
			VStack(spacing: 4) {
        Image(systemName: "calendar")
        Text(start, style: .time)
      }
    } else if entry.signInRequired {
      signInRequiredView
    } else if entry.loadFailed {
      loadFailedView
    } else {
      emptyView
    }
  }

  var signInRequiredView: some View {
		VStack(spacing: 4) {
      Image(systemName: "arrow.up.right.square")
      Text("Sign in", bundle: .module)
    }
  }

  var loadFailedView: some View {
    VStack(spacing: 4) {
      Image(systemName: "exclamationmark.triangle")
      Text("No data", bundle: .module)
    }
  }

  var emptyView: some View {
		VStack(spacing: 4) {
      Image(systemName: "graduationcap")
      Text("0 left", bundle: .module)
    }
  }
}
