//
//  TaxiListViewState.swift
//  BuddyDomain
//
//  Created by 하정우 on 3/6/26.
//

import Foundation

public enum TaxiListViewState: FailableState, Equatable {
  case loading
  case loaded(rooms: [TaxiRoom], locations: [TaxiLocation])
  case empty
  case error(message: String)

  public var isError: Bool {
    if case .error = self { true } else { false }
  }
}
