//
//  MyReviewsViewState.swift
//  BuddyDomain
//

import Foundation

public enum MyReviewsViewState: Equatable {
  case loading
  case loaded(MyReviews)
  case error(message: String)
}
