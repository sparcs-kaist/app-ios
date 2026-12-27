//
//  LectureSearchViewEvent.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 13/03/2026.
//

import BuddyDomain
import Foundation

enum LectureSearchViewEvent: Event {
  case lecturesSearched
  case lectureWishlisted
  case lectureUnwishlisted
  case orderChanged

  var source: String { "LectureSearchView" }

  var name: String {
    switch self {
    case .lecturesSearched:
      "lectures_searched"
    case .lectureWishlisted:
      "lecture_wishlisted"
    case .lectureUnwishlisted:
      "lecture_unwishlisted"
    case .orderChanged:
      "lecture_search_order_changed"
    }
  }

  var parameters: [String: Any] {
    switch self {
    default:
      ["source": source]
    }
  }
}
