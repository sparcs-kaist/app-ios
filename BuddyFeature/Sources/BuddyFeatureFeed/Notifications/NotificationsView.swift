//
//  NotificationsView.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 04/12/2026.
//

import SwiftUI
import BuddyDomain
import BuddyPreviewSupport

/// Comments and replies on your Feed and Ara posts, newest first. Taxi's notifications are left
/// out, as its chats show them.
struct NotificationsView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var viewModel: NotificationsViewModelProtocol

  /// Called once a notification has been chosen and the sheet is dismissing.
  private let onOpen: (InboxNotification.Destination) -> Void

  init(
    _ viewModel: NotificationsViewModelProtocol = NotificationsViewModel(),
    onOpen: @escaping (InboxNotification.Destination) -> Void
  ) {
    self._viewModel = State(initialValue: viewModel)
    self.onOpen = onOpen
  }

  var body: some View {
    NavigationStack {
      content
        .navigationTitle(Text("Notifications", bundle: .module))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
          // Presented as a sheet; swiping down is not the only way out.
          ToolbarItem(placement: .cancellationAction) {
            Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
              dismiss()
            }
          }
          ToolbarItem(placement: .primaryAction) {
            Button {
              Task { await viewModel.markAllRead() }
            } label: {
              // Not a `Label`: the toolbar shows only its icon, even with `.titleAndIcon`.
              HStack(spacing: 4) {
                Image(systemName: "checkmark")
                  .accessibilityHidden(true)
                Text("Read All", bundle: .module)
              }
            }
            .disabled(!viewModel.hasUnread)
          }
        }
        .alert(
          viewModel.alertState?.title ?? String(localized: "Error", bundle: .module),
          isPresented: $viewModel.isAlertPresented
        ) {
          Button(String(localized: "Okay", bundle: .module), role: .close) { }
        } message: {
          Text(viewModel.alertState?.message ?? String(localized: "Unexpected Error", bundle: .module))
        }
    }
    .task {
      await viewModel.fetchInitialData()
    }
  }

  @ViewBuilder
  private var content: some View {
    switch viewModel.state {
    case .loading:
      skeleton
    case .error(let message):
      ContentUnavailableView {
        Label(String(localized: "Unable to Load Notifications", bundle: .module), systemImage: "wifi.exclamationmark")
      } description: {
        Text(message)
      } actions: {
        Button(String(localized: "Try Again", bundle: .module)) {
          Task { await viewModel.refresh() }
        }
      }
    case .loaded:
      list
        .overlay {
          if viewModel.notifications.isEmpty {
            ContentUnavailableView {
              Label(String(localized: "No Notifications", bundle: .module), systemImage: "bell")
            } description: {
              Text("Comments and replies on your Feed and Ara posts appear here.", bundle: .module)
            }
            .allowsHitTesting(false)
          }
        }
    }
  }

  private var list: some View {
    List {
      ForEach(NotificationSection.group(viewModel.notifications), id: \.section) { group in
        Section {
          ForEach(group.notifications) { notification in
            row(notification)
          }
        } header: {
          sectionHeader(group.section.title)
        }
      }

      if viewModel.isLoadingMore {
        ProgressView()
          .frame(maxWidth: .infinity)
          .listRowSeparator(.hidden)
      } else if viewModel.loadMoreFailed {
        // The last row stays on screen, so it won't ask for the page again by itself.
        VStack(spacing: 4) {
          Text("Unable to load more notifications.", bundle: .module)
            .font(.subheadline)
            .foregroundStyle(.secondary)
          Button(String(localized: "Try Again", bundle: .module)) {
            Task { await viewModel.retryLoadMore() }
          }
        }
        .frame(maxWidth: .infinity)
        .listRowSeparator(.hidden)
      }
    }
    .listStyle(.plain)
    .scrollContentWidth()
    .refreshable { await viewModel.refresh() }
  }

  /// The list's own shape with placeholder rows, so nothing jumps when notifications arrive.
  private var skeleton: some View {
    List {
      Section {
        ForEach(Self.placeholders) { notification in
          NotificationRow(notification: notification)
            .notificationRowLayout()
        }
      } header: {
        sectionHeader(NotificationSection.today.title)
      }
    }
    .listStyle(.plain)
    .scrollContentWidth()
    .redacted(reason: .placeholder)
    .scrollDisabled(true)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  /// Read, so no unread dot or tint colours the skeleton, and of varied lengths, as real ones are.
  /// Their text is only ever shown redacted.
  private static let placeholders: [InboxNotification] = (0..<10).map { index in
    let titles = ["Lost my umbrella near N1", "Anyone up for dinner tonight?", "Shuttle bus times"]
    let bodies = [
      "I had the same problem with the shuttle this morning, so I ended up walking all the way.",
      "Thanks for sharing.",
      "Where was this taken? It looks amazing!",
      "I think I saw it at the front desk."
    ]
    return InboxNotification(
      id: "placeholder-\(index)",
      kind: .feedComment(name: "Nickname"),
      title: nil,
      body: bodies[index % bodies.count],
      destination: nil,
      isRead: true,
      createdAt: .now.addingTimeInterval(-3_600),
      postTitle: titles[index % titles.count]
    )
  }

  private func sectionHeader(_ title: String) -> some View {
    Text(title)
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(.secondary)
  }

  private func row(_ notification: InboxNotification) -> some View {
    Button {
      open(notification)
    } label: {
      NotificationRow(notification: notification)
    }
    .buttonStyle(.plain)
    .notificationRowLayout()
    // Unread rows are tinted, along with their dot, so what's new stands out at a glance.
    .listRowBackground(notification.isRead ? Color.clear : Color.indigo.opacity(0.08))
    .swipeActions(edge: .leading) {
      if !notification.isRead {
        Button(String(localized: "Mark as Read", bundle: .module), systemImage: "envelope.open") {
          viewModel.markRead(notification)
        }
        .tint(.accentColor)
      }
    }
    .task {
      await viewModel.loadMoreIfNeeded(after: notification)
    }
  }

  private func open(_ notification: InboxNotification) {
    Task {
      guard let destination = await viewModel.open(notification) else { return }
      dismiss()
      onOpen(destination)
    }
  }
}

/// A notification as a line in a list rather than a message: the post it's on, the comment, and
/// who did what underneath.
private struct NotificationRow: View {
  let notification: InboxNotification

  var body: some View {
    HStack(alignment: .notificationTitle, spacing: 8) {
      Circle()
        .fill(.tint)
        .frame(width: 8, height: 8)
        .opacity(notification.isRead ? 0 : 1)
        .alignmentGuide(.notificationTitle) { $0[VerticalAlignment.center] }
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          title
            .font(.subheadline)
            .fontWeight(notification.isRead ? .regular : .semibold)
            .lineLimit(1)
            .alignmentGuide(.notificationTitle) { $0[VerticalAlignment.center] }
            .frame(maxWidth: .infinity, alignment: .leading)

          Text(notification.createdAt.timeAgoDisplay)
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        if let body = notification.body, !body.isEmpty {
          Text(body)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }

        footnote
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityValue(notification.isRead ? Text("") : Text("Unread", bundle: .module))
  }

  /// The post the comment is on. Notifications sent before posts' titles were included have none,
  /// so they lead with what happened instead.
  private var title: Text {
    if let postTitle = notification.postTitle {
      Text(postTitle)
    } else {
      notification.action
    }
  }

  /// The service it's from, then what happened, unless the title already says.
  private var footnote: some View {
    HStack(spacing: 4) {
      Image(systemName: notification.sourceSymbolName)
        .imageScale(.small)
        .accessibilityHidden(true)
      Text(notification.sourceName)
        .fontWeight(.semibold)
      if notification.postTitle != nil {
        Text(verbatim: "·")
        notification.action
      }
    }
  }
}

private extension View {
  /// Insets and separator shared by the list's rows and their placeholders.
  func notificationRowLayout() -> some View {
    listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 16))
      .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 18 }
  }
}

private extension VerticalAlignment {
  /// The middle of a notification's title line, which its unread dot is centred on.
  enum NotificationTitle: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
  }

  static let notificationTitle = VerticalAlignment(NotificationTitle.self)
}

private extension InboxNotification {
  /// Who did what, such as "Reply from Bob".
  var action: Text {
    switch kind {
    case .feedComment(let name?), .araComment(let name?):
      Text("Comment from \(Text(name).bold())", bundle: .module)
    case .feedComment(nil), .araComment(nil):
      Text("Anonymous comment", bundle: .module)
    case .feedReply(let name?), .araReply(let name?):
      Text("Reply from \(Text(name).bold())", bundle: .module)
    case .feedReply(nil), .araReply(nil):
      Text("Anonymous reply", bundle: .module)
    case .other:
      Text(title ?? String(localized: "Notification", bundle: .module))
    }
  }

  var sourceName: String {
    switch kind {
    case .feedComment, .feedReply, .other:
      String(localized: "Feed", bundle: .module)
    case .araComment, .araReply:
      String(localized: "Ara", bundle: .module)
    }
  }

  /// The Feed and Boards tabs' symbols, so you can tell where a notification is from.
  var sourceSymbolName: String {
    switch kind {
    case .feedComment, .feedReply, .other:
      "text.rectangle.page"
    case .araComment, .araReply:
      "tray.full"
    }
  }
}

#Preview {
  NotificationsView(PreviewNotificationsViewModel()) { _ in }
}

#Preview("Loading") {
  NotificationsView(PreviewNotificationsViewModel(state: .loading, notifications: [])) { _ in }
}
