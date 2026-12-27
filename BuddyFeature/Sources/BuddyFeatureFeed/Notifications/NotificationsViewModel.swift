//
//  NotificationsViewModel.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import Foundation
import Observation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "NotificationsViewModel")

@MainActor
@Observable
public final class NotificationsViewModel: NotificationsViewModelProtocol {
  public private(set) var state: NotificationsViewState = .loading
  public private(set) var notifications: [InboxNotification] = []
  public private(set) var isLoadingMore: Bool = false
  public private(set) var loadMoreFailed: Bool = false
  public var alertState: AlertState? = nil
  public var isAlertPresented: Bool = false

  /// The badge's count covers pages not loaded yet, so it counts too.
  public var hasUnread: Bool { (store?.unreadCount ?? 0) > 0 || notifications.contains { !$0.isRead } }

  private var nextCursor: String? = nil
  /// Changes whenever the list is replaced by a fresh one, so a page fetched for the list it
  /// replaced is dropped rather than appended to the new one.
  private var listGeneration = 0
  /// Numbers each load of the first page, so only the latest one replaces the list.
  private var latestFirstPageRequest = 0
  /// Notifications marked read here. A page fetched before the server took that in still has them
  /// unread, so they are shown read whatever a page says. Nothing becomes unread again.
  private var readHere: Set<String> = []
  /// Goes up whenever every notification is marked read, so a page fetched before is shown read.
  private var allReadGeneration = 0
  private static let pageSize = 20

  // MARK: - Dependencies
  @ObservationIgnored private let repository: NotificationInboxRepositoryProtocol?
  @ObservationIgnored private let store: NotificationInboxStoreProtocol?
  @ObservationIgnored private let analyticsService: AnalyticsServiceProtocol?

  /// Resolved from the container unless given, as tests do: the container is shared by test
  /// suites running in parallel, so registering on it from one races the others' clean-up.
  public init(
    repository: NotificationInboxRepositoryProtocol? = Container.shared.notificationInboxRepository(),
    store: NotificationInboxStoreProtocol? = Container.shared.notificationInboxStore(),
    analyticsService: AnalyticsServiceProtocol? = Container.shared.analyticsService()
  ) {
    self.repository = repository
    self.store = store
    self.analyticsService = analyticsService
  }

  public func fetchInitialData() async {
    guard let repository else {
      state = .error(message: String(localized: "Notifications aren't available.", bundle: .module))
      return
    }

    latestFirstPageRequest += 1
    let request = latestFirstPageRequest
    let fetchedAllReadGeneration = allReadGeneration
    do {
      let page = try await repository.fetchNotifications(cursor: nil, limit: Self.pageSize)
      // A later refresh was started, and it replaces the list instead.
      guard request == latestFirstPageRequest else { return }
      listGeneration += 1
      notifications = withReadsHere(page.items, fetchedAllReadGeneration: fetchedAllReadGeneration)
      nextCursor = page.nextCursor
      // A page still loading belongs to the list just replaced and will be dropped, so the new
      // list's last row mustn't wait for it.
      isLoadingMore = false
      loadMoreFailed = false
      state = .loaded
    } catch {
      logger.error("Failed to fetch notifications: \(error.localizedDescription, privacy: .public)")
      // A failed pull to refresh keeps what's already shown.
      if notifications.isEmpty {
        state = .error(message: error.localizedDescription)
      } else {
        alertState = .init(
          title: String(localized: "Unable to load notifications.", bundle: .module),
          message: error.localizedDescription
        )
        isAlertPresented = true
      }
    }
    // The list is what the badge counts, so it's brought up to date with it.
    await store?.refresh()
  }

  public func refresh() async {
    await fetchInitialData()
  }

  public func loadMoreIfNeeded(after notification: InboxNotification) async {
    guard notification.id == notifications.last?.id else { return }
    await loadMore()
  }

  public func retryLoadMore() async {
    await loadMore()
  }

  private func loadMore() async {
    guard let nextCursor, !isLoadingMore, let repository else { return }

    let generation = listGeneration
    isLoadingMore = true
    loadMoreFailed = false
    // Once the list is replaced, a load for the new one may be under way: it's left to that.
    defer { if generation == listGeneration { isLoadingMore = false } }

    let fetchedAllReadGeneration = allReadGeneration
    do {
      let page = try await repository.fetchNotifications(cursor: nextCursor, limit: Self.pageSize)
      // Refreshed in the meantime: this page belongs to the list that was replaced.
      guard generation == listGeneration else { return }
      // Read in the meantime from a push, so the server's copy may be newer.
      let shownIDs = Set(notifications.map(\.id))
      let newItems = page.items.filter { !shownIDs.contains($0.id) }
      notifications.append(contentsOf: withReadsHere(newItems, fetchedAllReadGeneration: fetchedAllReadGeneration))
      self.nextCursor = page.nextCursor
    } catch {
      guard generation == listGeneration else { return }
      logger.error("Failed to load more notifications: \(error.localizedDescription, privacy: .public)")
      loadMoreFailed = true
      alertState = .init(
        title: String(localized: "Unable to load more notifications.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  public func open(_ notification: InboxNotification) async -> InboxNotification.Destination? {
    analyticsService?.logEvent(NotificationsViewEvent.notificationOpened(notification.kind))
    // Opening the post shouldn't wait for the server.
    markRead(notification)
    return notification.destination
  }

  public func markRead(_ notification: InboxNotification) {
    guard !notification.isRead,
          let index = notifications.firstIndex(where: { $0.id == notification.id }),
          !notifications[index].isRead else { return }
    notifications[index].isRead = true
    let id = notification.id
    readHere.insert(id)
    let markedAllReadGeneration = allReadGeneration
    Task { [weak self, store] in
      do {
        try await store?.markRead(id: id, wasUnread: true)
      } catch {
        // The server still counts it, so the list shows it unread again, matching the badge.
        // Unless every notification was marked read meanwhile: then the server has it read.
        guard let self, self.allReadGeneration == markedAllReadGeneration else { return }
        self.readHere.remove(id)
        guard let index = self.notifications.firstIndex(where: { $0.id == id }) else { return }
        self.notifications[index].isRead = false
      }
    }
  }

  public func markAllRead() async {
    guard let store else { return }

    do {
      try await store.markAllRead()
      allReadGeneration += 1
      for index in notifications.indices {
        notifications[index].isRead = true
      }
      analyticsService?.logEvent(NotificationsViewEvent.markedAllRead)
    } catch {
      logger.error("Failed to mark all notifications read: \(error.localizedDescription, privacy: .public)")
      alertState = .init(
        title: String(localized: "Unable to mark notifications as read.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
    }
  }

  private func withReadsHere(_ items: [InboxNotification], fetchedAllReadGeneration: Int) -> [InboxNotification] {
    let allRead = fetchedAllReadGeneration != allReadGeneration
    return items.map { item in
      var item = item
      if allRead || readHere.contains(item.id) { item.isRead = true }
      return item
    }
  }
}
