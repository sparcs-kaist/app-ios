//
//  NotificationsViewModelTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Testing
import Foundation
@testable import BuddyFeatureFeed
@testable import BuddyDomain
import BuddyTestSupport

@Suite("NotificationsViewModel Tests", .serialized)
@MainActor
struct NotificationsViewModelTests {
  private func notification(
    _ id: String,
    kind: InboxNotification.Kind = .feedComment(name: "Mina"),
    destination: InboxNotification.Destination? = .feedPost(id: "post"),
    isRead: Bool = false
  ) -> InboxNotification {
    InboxNotification(
      id: id, kind: kind, title: nil, body: "Hi", destination: destination,
      isRead: isRead, createdAt: Date(timeIntervalSince1970: 0)
    )
  }

  private func makeViewModel(
    _ repository: MockNotificationInboxRepository,
    _ store: MockNotificationInboxStore
  ) -> NotificationsViewModel {
    NotificationsViewModel(repository: repository, store: store, analyticsService: MockAnalyticsService())
  }

  /// Lets a task the view model started without waiting for it run.
  private func settle() async {
    for _ in 0..<10 { await Task.yield() }
  }

  @Test("Loads the first page and refreshes the badge")
  func loadsFirstPage() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2"), notification("1", isRead: true)], nextCursor: "1"))
    ]
    let store = MockNotificationInboxStore()

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    #expect(viewModel.state == .loaded)
    #expect(viewModel.notifications.map(\.id) == ["2", "1"])
    #expect(viewModel.hasUnread)
    #expect(repository.requestedCursors == [nil])
    #expect(store.refreshCallCount == 1)
  }

  @Test("A failed first load shows an error")
  func failedFirstLoad() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [.failure(TestError.testFailure)]
    let store = MockNotificationInboxStore()

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    #expect(viewModel.state == .error(message: "Test failure"))
  }

  @Test("A failed refresh keeps what's shown and alerts")
  func failedRefreshKeepsList() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("1")], nextCursor: nil)),
      .failure(TestError.testFailure),
    ]
    let store = MockNotificationInboxStore()

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()
    await viewModel.refresh()

    #expect(viewModel.state == .loaded)
    #expect(viewModel.notifications.map(\.id) == ["1"])
    #expect(viewModel.isAlertPresented)
  }

  @Test("Loads the next page only after the last notification, without duplicates")
  func loadsNextPage() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("3"), notification("2")], nextCursor: "2")),
      .success(InboxNotificationPage(items: [notification("2"), notification("1")], nextCursor: nil)),
    ]
    let store = MockNotificationInboxStore()

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    await viewModel.loadMoreIfNeeded(after: viewModel.notifications[0])
    #expect(repository.requestedCursors == [nil])

    await viewModel.loadMoreIfNeeded(after: viewModel.notifications[1])
    #expect(repository.requestedCursors == [nil, "2"])
    #expect(viewModel.notifications.map(\.id) == ["3", "2", "1"])

    // The last page has no cursor after it.
    await viewModel.loadMoreIfNeeded(after: viewModel.notifications[2])
    #expect(repository.requestedCursors == [nil, "2"])
  }

  @Test("Opening an unread notification marks it read and returns where it leads")
  func openMarksRead() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(
        items: [notification("1", kind: .araReply(name: "Alice"), destination: .araPost(id: 42))],
        nextCursor: nil
      ))
    ]
    let store = MockNotificationInboxStore()
    store.unreadCount = 1

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    let destination = await viewModel.open(viewModel.notifications[0])
    await settle()

    #expect(destination == .araPost(id: 42))
    #expect(viewModel.notifications[0].isRead)
    #expect(!viewModel.hasUnread)
    #expect(store.markedRead.map(\.id) == ["1"])
    #expect(store.unreadCount == 0)
  }

  @Test("Opening a read notification doesn't mark it again")
  func openReadDoesNothing() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("1", isRead: true)], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()
    let destination = await viewModel.open(viewModel.notifications[0])
    await settle()

    #expect(destination == .feedPost(id: "post"))
    #expect(store.markedRead.isEmpty)
  }

  @Test("Swiping marks one notification read without opening it")
  func swipeMarksRead() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2"), notification("1")], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()
    store.unreadCount = 2

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()
    viewModel.markRead(viewModel.notifications[1])
    // Marking it again, as a stale row could, doesn't lower the count twice.
    viewModel.markRead(viewModel.notifications[1])
    await settle()

    #expect(viewModel.notifications.map(\.isRead) == [false, true])
    #expect(store.markedRead.map(\.id) == ["1"])
    #expect(store.unreadCount == 1)
  }

  @Test("Mark All as Read marks every notification read")
  func markAllRead() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2"), notification("1")], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()
    store.unreadCount = 2

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()
    await viewModel.markAllRead()

    #expect(!viewModel.hasUnread)
    #expect(store.unreadCount == 0)
  }

  @Test("A failed Mark All as Read leaves them unread and alerts")
  func failedMarkAllRead() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("1")], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()
    store.markAllReadError = TestError.testFailure

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()
    await viewModel.markAllRead()

    #expect(viewModel.hasUnread)
    #expect(viewModel.isAlertPresented)
  }

  @Test("A failed mark-read shows the notification unread again")
  func failedMarkReadReverts() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("1")], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()
    store.markReadError = TestError.testFailure

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()
    viewModel.markRead(viewModel.notifications[0])
    await settle()

    #expect(viewModel.hasUnread)
  }

  /// Holds pages the repository returns until `release` is called.
  private func holdPages(of repository: MockNotificationInboxRepository) -> @Sendable () -> Void {
    let (stream, continuation) = AsyncStream<Void>.makeStream()
    repository.beforeReturningNotifications = {
      for await _ in stream { break }
    }
    return {
      repository.beforeReturningNotifications = nil
      continuation.finish()
    }
  }

  @Test("Mark All as Read is on while the badge counts unread ones not loaded yet")
  func hasUnreadCountsPagesNotLoaded() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2", isRead: true)], nextCursor: "2"))
    ]
    let store = MockNotificationInboxStore()
    store.unreadCount = 1

    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    #expect(viewModel.hasUnread)
  }

  @Test("A refresh fetched before a notification was read keeps it read")
  func refreshKeepsReadsHere() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2"), notification("1")], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()
    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    let release = holdPages(of: repository)
    let refreshing = Task { await viewModel.refresh() }
    await settle()
    viewModel.markRead(viewModel.notifications[1])
    release()
    await refreshing.value

    #expect(viewModel.notifications.map(\.isRead) == [false, true])
  }

  @Test("A page fetched before Mark All as Read shows read")
  func pageFetchedBeforeMarkAllReadShowsRead() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2")], nextCursor: "2")),
      .success(InboxNotificationPage(items: [notification("1")], nextCursor: nil)),
    ]
    let store = MockNotificationInboxStore()
    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    let release = holdPages(of: repository)
    let loading = Task { await viewModel.loadMoreIfNeeded(after: viewModel.notifications[0]) }
    await settle()
    await viewModel.markAllRead()
    release()
    await loading.value

    #expect(viewModel.notifications.map(\.id) == ["2", "1"])
    #expect(viewModel.notifications.allSatisfy { $0.isRead })
  }

  @Test("Refreshing while a page loads lets the new list load its next page")
  func refreshDuringLoadMoreKeepsPaging() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("old-2")], nextCursor: "old-2")),
      .success(InboxNotificationPage(items: [notification("old-1")], nextCursor: nil)),
      .success(InboxNotificationPage(items: [notification("3")], nextCursor: "3")),
      .success(InboxNotificationPage(items: [notification("2")], nextCursor: nil)),
    ]
    let store = MockNotificationInboxStore()
    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    // Only the old list's next page is held.
    let (stream, continuation) = AsyncStream<Void>.makeStream()
    repository.beforeReturningNotifications = { for await _ in stream { break } }
    let loadingOld = Task { await viewModel.loadMoreIfNeeded(after: viewModel.notifications[0]) }
    await settle()
    repository.beforeReturningNotifications = nil

    await viewModel.refresh()
    #expect(!viewModel.isLoadingMore)
    await viewModel.loadMoreIfNeeded(after: viewModel.notifications[0])

    continuation.finish()
    await loadingOld.value

    #expect(repository.requestedCursors == [nil, "old-2", nil, "3"])
    #expect(viewModel.notifications.map(\.id) == ["3", "2"])
    #expect(!viewModel.isLoadingMore)
  }

  @Test("A mark-read that fails after Mark All as Read leaves the notification read")
  func failedMarkReadAfterMarkAllReadStaysRead() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2"), notification("1")], nextCursor: nil))
    ]
    let store = MockNotificationInboxStore()
    store.markReadError = TestError.testFailure
    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    let (stream, continuation) = AsyncStream<Void>.makeStream()
    store.beforeFinishingMarkRead = { for await _ in stream { break } }
    viewModel.markRead(viewModel.notifications[1])
    await settle()
    await viewModel.markAllRead()
    continuation.finish()
    await settle()

    #expect(store.markedRead.map(\.id) == ["1"])
    #expect(viewModel.notifications.allSatisfy { $0.isRead })
  }

  @Test("A page that failed to load can be tried again")
  func retryLoadMore() async {
    let repository = MockNotificationInboxRepository()
    repository.fetchNotificationsResults = [
      .success(InboxNotificationPage(items: [notification("2")], nextCursor: "2")),
      .failure(TestError.testFailure),
      .success(InboxNotificationPage(items: [notification("1")], nextCursor: nil)),
    ]
    let store = MockNotificationInboxStore()
    let viewModel = makeViewModel(repository, store)
    await viewModel.fetchInitialData()

    await viewModel.loadMoreIfNeeded(after: viewModel.notifications[0])
    #expect(viewModel.loadMoreFailed)

    await viewModel.retryLoadMore()
    #expect(!viewModel.loadMoreFailed)
    #expect(repository.requestedCursors == [nil, "2", "2"])
    #expect(viewModel.notifications.map(\.id) == ["2", "1"])
  }

  @Test("Without a repository the list shows an error rather than loading forever")
  func missingRepository() async {
    let viewModel = NotificationsViewModel(
      repository: nil, store: MockNotificationInboxStore(), analyticsService: MockAnalyticsService()
    )
    await viewModel.fetchInitialData()

    if case .error = viewModel.state {} else { Issue.record("Expected an error state") }
  }
}
