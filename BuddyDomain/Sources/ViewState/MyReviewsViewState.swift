//
//  MyReviewsViewState.swift
//  BuddyDomain
//

import Foundation

public enum MyReviewsViewState: FailableState, Equatable {
  case loading
  case loaded(MyReviews)
  case error(message: String)

  public var isError: Bool {
    if case .error = self { true } else { false }
  }
}
