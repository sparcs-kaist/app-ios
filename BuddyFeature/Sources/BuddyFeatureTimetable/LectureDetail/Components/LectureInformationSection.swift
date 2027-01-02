//
//  LectureInformationSection.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 26/06/2025.
//

import SwiftUI
import BuddyDomain

/// The "Information" section of a lecture detail: code, type, department, etc.
struct LectureInformationSection: View {
  let lecture: Lecture
  let lectureClass: LectureClass?
  /// Shows a row for the syllabus when set.
  let onOpenSyllabus: (() -> Void)?

  @Environment(\.openCourse) private var openCourse

  var body: some View {
    VStack {
      HStack {
        Text("Information", bundle: .module)
          .font(.title3)
          .fontWeight(.bold)
        Spacer()
        // Every semester and professor of this course, beyond this one lecture.
        if let openCourse {
          Button {
            openCourse(lecture.courseID, lecture.name)
          } label: {
            viewCourseLabel
          }
        } else {
          NavigationLink {
            CourseView(courseID: lecture.courseID, name: lecture.name)
          } label: {
            viewCourseLabel
          }
        }
      }

      LectureDetailRow(title: String(localized: "Code", bundle: .module), description: lecture.code)
      LectureDetailRow(
        title: String(localized: "Type", bundle: .module),
        description: lecture.type.displayName.localized()
      )
      LectureDetailRow(title: String(localized: "Department", bundle: .module), description: lecture.department.name)
      // What tells this section apart from the others, as for Leadership sections.
      if let topic = SectionLabel.topic(from: lecture.subtitle) {
        LectureDetailRow(title: String(localized: "Subtitle", bundle: .module), description: topic)
      }
      LectureDetailRow(
        title: String(localized: "Professor", bundle: .module),
        description: lecture.professors.isEmpty ? String(localized: "Unknown", bundle: .module) : lecture.professors.map { $0.name }.joined(separator: "\n")
      )
      if let lectureClass {
        LectureDetailRow(
          title: String(localized: "Classroom", bundle: .module),
          // Blank until the class is given a room.
          description: lectureClass.location.trimmingCharacters(in: .whitespaces).isEmpty
            ? String(localized: "Unknown", bundle: .module)
            : lectureClass.location
        )
      }
      LectureDetailRow(title: String(localized: "Capacity", bundle: .module), description: String(lecture.capacity))
      LectureDetailRow(
        title: String(localized: "Exams", bundle: .module),
        description: lecture.exams.isEmpty ? String(localized: "Unknown", bundle: .module) : lecture.exams
          .map { $0.description }
          .joined(separator: "\n")
      )
      if let onOpenSyllabus {
        syllabusRow(action: onOpenSyllabus)
      }
    }
  }

  /// A `LectureDetailRow` to tap, with what it opens in place of a value.
  @ViewBuilder
  private func syllabusRow(action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack {
        Text("Syllabus", bundle: .module)
          .foregroundStyle(.secondary)
        Spacer()
        HStack(spacing: 4) {
          Text("View", bundle: .module)
          Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .accessibilityHidden(true)
        }
        .foregroundStyle(.tint)
      }
      .font(.callout)
      .padding(.vertical, 4)
      // Up to the dividers, past the space between rows.
      .contentShape(Rectangle().inset(by: -8))
    }
    .buttonStyle(.plain)
    Divider()
  }

  private var viewCourseLabel: some View {
    HStack(spacing: 4) {
      Text("View Course", bundle: .module)
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
    }
    .font(.subheadline)
  }
}
