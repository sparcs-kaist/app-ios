//
//  MyReviewsViewEvent.swift
//  BuddyFeature
//

import BuddyDomain
import Foundation

enum MyReviewsViewEvent: Event {
  case reviewsLoaded
  case reviewSaved

  var source: String { "MyReviewsView" }

  var name: String {
    switch self {
    case .reviewsLoaded:
      "my_reviews_loaded"
    case .reviewSaved:
      "my_review_saved"
    }
  }

  var parameters: [String: Any] { ["source": source] }
}
