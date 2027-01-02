//
//  LectureDetailViewEvent.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 13/03/2026.
//

import BuddyDomain
import Foundation

enum LectureDetailViewEvent: Event {
  case courseLoaded
  case reviewsLoaded
  case syllabusOpened

  var source: String { "LectureDetailView" }

  var name: String {
    switch self {
    case .courseLoaded:
      "course_loaded"
    case .reviewsLoaded:
      "reviews_loaded"
    case .syllabusOpened:
      "syllabus_opened"
    }
  }

  var parameters: [String: Any] {
    switch self {
    default:
      ["source": source]
    }
  }
}
