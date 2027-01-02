//
//  PreviewNotificationInbox.swift
//  BuddyPreviewSupport
//
//  Created by Soongyu Kwon on 04/12/2026.
//

#if DEBUG
import Foundation
import Observation
import Factory
import BuddyDomain

/// A notification list held in memory, with a spread of kinds, ages and read states.
public final class PreviewNotificationInboxRepository: NotificationInboxRepositoryProtocol, @unchecked Sendable {
  private let lock = NSLock()
  private var notifications: [InboxNotification]

  public init(notifications: [InboxNotification] = PreviewNotificationInboxRepository.samples) {
    self.notifications = notifications
  }

  public func fetchNotifications(cursor: String?, limit: Int) async throws -> InboxNotificationPage {
    lock.withLock {
      let start = cursor.flatMap { id in notifications.firstIndex { $0.id == id }.map { $0 + 1 } } ?? 0
      let page = Array(notifications[min(start, notifications.count)...].prefix(limit))
      let next = start + page.count < notifications.count ? page.last?.id : nil
      return InboxNotificationPage(items: page, nextCursor: next)
    }
  }

  public func fetchUnreadCount() async throws -> Int {
    lock.withLock { notifications.filter { !$0.isRead }.count }
  }

  public func markRead(id: String) async throws {
    lock.withLock {
      if let index = notifications.firstIndex(where: { $0.id == id }) {
        notifications[index].isRead = true
      }
    }
  }

  public func markAllRead() async throws {
    lock.withLock {
      for index in notifications.indices { notifications[index].isRead = true }
    }
  }

  public static var samples: [InboxNotification] {
    let now = Date.now
    func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
    return [
      InboxNotification(
        id: "14", kind: .araReply(name: "Taxi Lover"), title: nil,
        body: "I had the same problem with the shuttle this morning. It left the main gate five minutes early!",
        destination: .araPost(id: 1), isRead: false, createdAt: ago(2),
        postTitle: "아침 셔틀이 정류장을 그냥 지나쳤어요"
      ),
      InboxNotification(
        id: "13", kind: .feedComment(name: "Mina"), title: nil, body: "Where was this taken? It looks amazing 😍",
        destination: .feedPost(id: "post"), isRead: false, createdAt: ago(18),
        postTitle: "Sunset from the duck pond tonight 🌅"
      ),
      InboxNotification(
        id: "12", kind: .araComment(name: nil), title: nil, body: "Thanks for sharing.",
        destination: .araPost(id: 2), isRead: false, createdAt: ago(95),
        postTitle: "중간고사 기출 공유합니다"
      ),
      InboxNotification(
        id: "11", kind: .feedReply(name: "Jun"), title: nil,
        body: "Agreed. The new library hours are so much better for exam season, especially the 24-hour reading room on the second floor.",
        destination: .feedPost(id: "post"), isRead: true, createdAt: ago(60 * 5),
        postTitle: "The library is open 24/7 from next week!"
      ),
      InboxNotification(
        id: "10", kind: .araComment(name: "넙죽이"), title: nil, body: "기숙사 세탁기 고장 신고는 어디로 하나요?",
        destination: .araPost(id: 3), isRead: false, createdAt: ago(60 * 26),
        postTitle: "세탁실 이용 시간 질문"
      ),
      InboxNotification(
        id: "9", kind: .feedComment(name: nil), title: nil, body: "Count me in!",
        destination: .feedPost(id: "post"), isRead: true, createdAt: ago(60 * 30),
        postTitle: "Badminton at the sports complex tonight?"
      ),
      InboxNotification(
        id: "8", kind: .araReply(name: nil), title: nil, body: "Same here.",
        destination: .araPost(id: 4), isRead: true, createdAt: ago(60 * 47),
        postTitle: "익명 게시판 질문 있습니다"
      ),
      InboxNotification(
        id: "7", kind: .feedComment(name: "Sora"), title: nil, body: "See you at the festival 🎉",
        destination: .feedPost(id: "post"), isRead: true, createdAt: ago(60 * 24 * 3),
        postTitle: "Who's going to the festival on Friday?"
      ),
      InboxNotification(
        id: "6", kind: .araComment(name: "Alice"), title: nil,
        body: "The last bus to Daejeon station leaves at 11:30 from the main gate on weekdays.",
        destination: .araPost(id: 5), isRead: true, createdAt: ago(60 * 24 * 5),
        postTitle: "대전역 가는 막차 시간 아시는 분"
      ),
      InboxNotification(
        id: "5", kind: .feedReply(name: "Jun"), title: nil, body: "9pm works for me.",
        destination: .feedPost(id: "post"), isRead: true, createdAt: ago(60 * 24 * 9),
        postTitle: "Study group for Data Structures"
      ),
      InboxNotification(
        id: "4", kind: .araReply(name: "Bob"), title: nil, body: "Only on Saturdays, I think.",
        destination: .araPost(id: 6), isRead: true, createdAt: ago(60 * 24 * 20),
        postTitle: "주말에도 셔틀 운행하나요?"
      ),
      InboxNotification(
        id: "3", kind: .feedComment(name: "Sora"), title: nil, body: nil,
        destination: .feedPost(id: "post"), isRead: true, createdAt: ago(60 * 24 * 40)
      ),
    ]
  }
}

/// An unread count kept in step with a ``PreviewNotificationInboxRepository``.
@MainActor
@Observable
public final class PreviewNotificationInboxStore: NotificationInboxStoreProtocol {
  public private(set) var unreadCount: Int = 0
  @ObservationIgnored private let repository: NotificationInboxRepositoryProtocol

  public init(repository: NotificationInboxRepositoryProtocol) {
    self.repository = repository
    Task { await refresh() }
  }

  public func refresh() async {
    unreadCount = (try? await repository.fetchUnreadCount()) ?? 0
  }

  public func markRead(id: String, wasUnread: Bool) async throws {
    try await repository.markRead(id: id)
    await refresh()
  }

  public func markAllRead() async throws {
    try await repository.markAllRead()
    await refresh()
  }
}

extension Container {
  /// Fills the notification list, and the badge counting it, with ``PreviewNotificationInboxRepository``'s samples.
  @MainActor
  public static func setupNotificationInboxPreview() {
    let repository = PreviewNotificationInboxRepository()
    let store = PreviewNotificationInboxStore(repository: repository)
    Container.shared.notificationInboxRepository.preview { repository }
    Container.shared.notificationInboxStore.preview { store }
  }
}
#endif
