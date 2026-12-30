//
//  LectureClassroomRow.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureMap

/// The classroom of a lecture. Once its building is known, it opens to show where that is on campus.
struct LectureClassroomRow: View {
  let lectureClass: LectureClass
  let building: CampusPlace?
  /// Called once the map has opened, which may be past the edge of the screen.
  let onExpand: () -> Void

  @State private var isExpanded = false

  private var title: String { String(localized: "Classroom", bundle: .module) }

  var body: some View {
    if let building {
      VStack(spacing: 8) {
        Button {
          withAnimation(.snappy) { isExpanded.toggle() }
          if isExpanded {
            // On the next update, when the row has the map's height.
            Task { onExpand() }
          }
        } label: {
          HStack {
            Text(title)
              .foregroundStyle(.secondary)
            Spacer()
            Text(lectureClass.location)
              .multilineTextAlignment(.trailing)
            Image(systemName: "chevron.down")
              .font(.footnote.weight(.semibold))
              .foregroundStyle(.secondary)
              .rotationEffect(.degrees(isExpanded ? -180 : 0))
          }
          .font(.callout)
          .padding(.vertical, 4)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(
          isExpanded ? Text("Hides the map", bundle: .module) : Text("Shows the building on the map", bundle: .module)
        )

        if isExpanded {
          CampusBuildingMap(building: building)
            .frame(height: 200)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
              // The Map tab has the building's details and the way there.
              Button {
                PendingDeepLink.post(.campusPlace(id: building.id))
              } label: {
                Text("View Details in Map", bundle: .module)
                  .font(.footnote.weight(.semibold))
              }
              .buttonStyle(.glass)
              .padding(10)
            }
            .padding(.bottom, 4)
            .transition(.opacity)
        }
      }
      .id(LectureInformationSection.RowID.classroom)
      Divider()
    } else {
      LectureDetailRow(
        title: title,
        // Blank until the class is given a room.
        description: lectureClass.location.trimmingCharacters(in: .whitespaces).isEmpty
          ? String(localized: "Unknown", bundle: .module)
          : lectureClass.location
      )
    }
  }
}
