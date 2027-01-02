//
//  MyReviewsViewModelProtocol.swift
//  BuddyDomain
//

import Foundation
import Observation

@MainActor
public protocol MyReviewsViewModelProtocol: Observable {
  var state: MyReviewsViewState { get }
  var alertState: AlertState? { get set }
  var isAlertPresented: Bool { get set }

  /// Loads unless already loaded.
  func load() async
  /// Loads again, keeping what's shown if that fails.
  func refresh() async
  /// Shows a review just written or edited.
  func reviewSaved() async
}
