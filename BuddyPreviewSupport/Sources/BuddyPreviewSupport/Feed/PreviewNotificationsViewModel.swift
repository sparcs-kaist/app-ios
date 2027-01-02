//
//  PreviewNotificationsViewModel.swift
//  BuddyPreviewSupport
//
//  Created by Soongyu Kwon on 04/12/2026.
//

#if DEBUG
import Foundation
import Observation
import BuddyDomain

@MainActor
@Observable
public final class PreviewNotificationsViewModel: NotificationsViewModelProtocol {
  public var state: NotificationsViewState
  public var notifications: [InboxNotification]
  public var isLoadingMore: Bool = false
  public var loadMoreFailed: Bool = false
  public var alertState: AlertState?
  public var isAlertPresented: Bool = false

  public var hasUnread: Bool { notifications.contains { !$0.isRead } }

  public init(state: NotificationsViewState = .loaded, notifications: [InboxNotification] = PreviewNotificationsViewModel.samples) {
    self.state = state
    self.notifications = notifications
  }

  public func fetchInitialData() async {}
  public func refresh() async {}
  public func loadMoreIfNeeded(after notification: InboxNotification) async {}
  public func retryLoadMore() async {}

  public func open(_ notification: InboxNotification) async -> InboxNotification.Destination? {
    if let index = notifications.firstIndex(where: { $0.id == notification.id }) {
      notifications[index].isRead = true
    }
    return notification.destination
  }

  public func markRead(_ notification: InboxNotification) {
    if let index = notifications.firstIndex(where: { $0.id == notification.id }) {
      notifications[index].isRead = true
    }
  }

  public func markAllRead() async {
    for index in notifications.indices {
      notifications[index].isRead = true
    }
  }

  public static let samples: [InboxNotification] = [
    InboxNotification(
      id: "4", kind: .araReply(name: "Taxi Lover"), title: nil,
      body: "I had the same problem with the shuttle this morning.",
      destination: .araPost(id: 1), isRead: false, createdAt: .now.addingTimeInterval(-120)
    ),
    InboxNotification(
      id: "3", kind: .feedComment(name: "Jun"), title: nil, body: "Where was this taken? It looks amazing!",
      destination: .feedPost(id: "post"), isRead: false, createdAt: .now.addingTimeInterval(-3_600)
    ),
    InboxNotification(
      id: "2", kind: .araComment(name: nil), title: nil, body: "Thanks for sharing.",
      destination: .araPost(id: 2), isRead: true, createdAt: .now.addingTimeInterval(-86_400)
    ),
    InboxNotification(
      id: "1", kind: .feedReply(name: "Jun"), title: nil, body: "Agreed.",
      destination: .feedPost(id: "post"), isRead: true, createdAt: .now.addingTimeInterval(-259_200)
    ),
  ]
}
#endif
