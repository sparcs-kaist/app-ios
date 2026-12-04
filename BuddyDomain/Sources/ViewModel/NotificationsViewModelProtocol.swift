//
//  NotificationsViewModelProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation

@MainActor
public protocol NotificationsViewModelProtocol: Observable {
  var state: NotificationsViewState { get }
  var notifications: [InboxNotification] { get }
  var isLoadingMore: Bool { get }
  var hasUnread: Bool { get }
  var alertState: AlertState? { get }
  var isAlertPresented: Bool { get set }

  func fetchInitialData() async
  func refresh() async
  /// Loads the next page once `notification`, the last one shown, appears.
  func loadMoreIfNeeded(after notification: InboxNotification) async
  /// Marks the notification read and returns where it leads, if anywhere.
  func open(_ notification: InboxNotification) async -> InboxNotification.Destination?
  /// Marks the notification read without opening it.
  func markRead(_ notification: InboxNotification)
  func markAllRead() async
}
