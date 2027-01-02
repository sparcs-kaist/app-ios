//
//  UpcomingClassRectangleWidgetView.swift
//  soap
//
//  Created by Soongyu Kwon on 07/10/2025.
//

import Foundation
import SwiftUI
import WidgetKit
import BuddyDomain

public struct UpcomingClassRectangleWidgetView: View {
  @Environment(\.widgetRenderingMode) var renderingMode

  var entry: LectureEntry

  public init(entry: LectureEntry) {
    self.entry = entry
  }

  private var accentColor: Color {
    renderingMode == .fullColor ? entry.backgroundColor : .primary
  }

  public var body: some View {
    if let title = entry.title, let timeDescription = entry.timeDescription {
      VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .center) {
          Circle()
            .frame(width: 12, height: 12)

          Text(timeDescription)
            .fontDesign(.rounded)
            .lineLimit(1)
            .fontWeight(.semibold)
        }
        .foregroundStyle(accentColor)
        .widgetAccentable()

        Group {
          Text(title)
            .fontWeight(.semibold)
          HStack {
            Text(entry.location ?? "")
              .foregroundStyle(.secondary)
            Spacer()
          }
        }
        .minimumScaleFactor(0.8)
      }
    } else if entry.signInRequired {
      signInRequiredView
    } else if entry.loadFailed {
      loadFailedView
    } else {
      emptyView
    }
  }

  private var signInRequiredView: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .center) {
        Circle()
          .frame(width: 12, height: 12)
          .padding(.top, 2)

        Text("Sign in Required", bundle: .module)
          .minimumScaleFactor(0.9)
          .lineLimit(1)
          .fontWeight(.semibold)
      }
			.foregroundStyle(Color.indigo)
			.widgetAccentable()

      HStack {
        Text("Open Buddy on your iPhone to continue", bundle: .module)
          .multilineTextAlignment(.leading)
        Spacer()
      }
      .minimumScaleFactor(0.8)
    }
  }

  private var loadFailedView: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .center) {
        Circle()
          .frame(width: 12, height: 12)
          .padding(.top, 2)

        Text("Couldn't load classes", bundle: .module)
          .minimumScaleFactor(0.75)
          .lineLimit(1)
          .fontWeight(.semibold)
      }
			.foregroundStyle(Color.indigo)
			.widgetAccentable()

      HStack {
        Text("Open Buddy to try again", bundle: .module)
          .multilineTextAlignment(.leading)
        Spacer()
      }
      .minimumScaleFactor(0.8)
    }
  }

  @ViewBuilder
  var emptyView: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .center) {
        Circle()
          .frame(width: 12, height: 12)
          .padding(.top, 2)

        Text("No more classes", bundle: .module)
          .minimumScaleFactor(0.9)
          .lineLimit(1)
          .fontWeight(.semibold)
      }
			.foregroundStyle(Color.indigo)
			.widgetAccentable()

      HStack {
        Text("Enjoy your day", bundle: .module)
          .multilineTextAlignment(.leading)
        Spacer()
      }
      .minimumScaleFactor(0.8)
    }
    Spacer()
  }
}
