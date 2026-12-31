//
//  PlaceReviewError.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation

/// Why the server refused a review: each a different thing for the user to do.
public enum PlaceReviewError: Error, LocalizedError, SourcedError, Sendable, Equatable {
  public var source: ErrorSource { .repository }

  /// The user already has as many reviews of this place as they may.
  case limitReached
  /// Too many reviews in a short time, deleted ones included; `retryAfter` is how long to wait,
  /// when the server says.
  case tooSoon(retryAfter: TimeInterval?)

  public var errorDescription: String? {
    switch self {
    case .limitReached:
      String(localized: "You’ve already left as many reviews as you can here. Edit or delete one instead.", bundle: .module)
    case .tooSoon(let retryAfter):
      if let retryAfter, retryAfter > 0 {
        String(localized: "You’ve reviewed too often. Try again in \(Self.formattedWait(retryAfter)).", bundle: .module)
      } else {
        String(localized: "You’ve reviewed too often. Try again later.", bundle: .module)
      }
    }
  }

  /// "2 minutes" or "1 hour, 5 minutes", rounded up to the minute.
  private static func formattedWait(_ seconds: TimeInterval) -> String {
    let minutes = Int((seconds / 60).rounded(.up))
    return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
  }
}
