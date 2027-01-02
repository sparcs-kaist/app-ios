//
//  PreviewTaxiChatListViewModel.swift
//  BuddyPreviewSupport
//
//  Created by 하정우 on 3/7/26.
//

#if DEBUG
import Foundation
import BuddyDomain

@MainActor
@Observable
public class PreviewTaxiChatListViewModel: TaxiChatListViewModelProtocol {
  public var state: TaxiChatListViewState
  public var alertState: AlertState?
  public var isAlertPresented: Bool = false
  public var taxiUser: TaxiUser? = .mock
  public var unreadCounts: [String: Int] = [:]
  public var totalUnreadCount: Int = 0
  
  public init(state: TaxiChatListViewState) {
    self.state = state
  }
  
  public func fetchData() async { }
}
#endif
