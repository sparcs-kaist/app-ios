//
//  FeedPostView.swift
//  soap
//
//  Created by Soongyu Kwon on 24/08/2025.
//

import Foundation
import SwiftUI
import NukeUI
import Factory
import BuddyDomain
import BuddyFeatureShared
import BuddyPreviewSupport
import FirebaseAnalytics
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "FeedPostView")

struct FeedPostView: View {
  @Binding var post: FeedPost
  let onDelete: (() async throws -> Void)?

  @Environment(\.dismiss) private var dismiss
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @State private var viewport: CGSize = .zero

  @State private var showDeleteConfirmation: Bool = false

  @FocusState private var isWritingCommentFocusState: Bool

  /// The comment to pin to the top while a reply to it is being written.
  private var replyScrollTargetID: String? {
    isWritingCommentFocusState ? viewModel.targetComment?.id : nil
  }

  @State private var showTranslateSheet: Bool = false

  @State private var viewModel: FeedPostViewModelProtocol

  /// The comment to show once it loads, cleared when it has been.
  @Binding private var commentTarget: CommentTarget<String>?
  @State private var spotlight = CommentSpotlight<String>()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(
    post: Binding<FeedPost>,
    viewModel: FeedPostViewModelProtocol = FeedPostViewModel(),
    commentTarget: Binding<CommentTarget<String>?> = .constant(nil),
    onDelete: (() async throws -> Void)?
  ) {
    self._post = post
    self._viewModel = State(initialValue: viewModel)
    self._commentTarget = commentTarget
    self.onDelete = onDelete
  }

  var body: some View {
    ScrollViewReader { proxy in
      Group {
        if usesPanes {
          FeedPostPanes {
            column { postSection }
          } comments: {
            column { commentsSection }
              .safeAreaBar(edge: .bottom) {
                inputBar(proxy: proxy)
              }
          }
        } else {
          column {
            postSection
            commentsSection
          }
        }
      }
      .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
      .modifier(FeedPostNavigationBar(isPinned: usesPanes))
      .onChange(of: replyScrollTargetID) { _, id in
        guard let id else { return }
        spotlight.release()
        // Wait a turn so the bottom spacer is laid out before scrolling.
        Task { @MainActor in
          withAnimation(.spring) {
            proxy.scrollTo(id, anchor: .top)
          }
        }
      }
      .task(id: post.id) {
        await viewModel.fetchComments(postID: post.id, initial: true)
        showTargetComment(proxy: proxy)
        await viewModel.fetchFeedUser()
      }
      .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { notification in
        guard case .feedPost(post.id, _) = notification.object as? DeepLink else { return }
        Task {
          await viewModel.fetchComments(postID: post.id, initial: true)
          showTargetComment(proxy: proxy)
        }
      }
      .refreshable {
        await viewModel.fetchComments(postID: post.id, initial: false)
      }
      .navigationTitle(String(localized: "Post", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbarVisibility(.hidden, for: .tabBar)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          moreMenu
        }
      }
      .translationPresentation(isPresented: $showTranslateSheet, text: post.content)
      .scrollDismissesKeyboard(.interactively)
      .safeAreaBar(edge: .bottom) {
        if !usesPanes {
          inputBar(proxy: proxy)
        }
      }
      .alert(
        viewModel.alertState?.title ?? String(localized: "Error", bundle: .module),
        isPresented: $viewModel.isAlertPresented,
        actions: {
          Button(String(localized: "Okay", bundle: .module), role: .close) { }
        }, message: {
          Text(viewModel.alertState?.message ?? String(localized: "Unexpected Error", bundle: .module))
        }
      )
    }
    .analyticsScreen(
      name: "Feed Post",
      class: String(describing: Self.self),
      extraParameters: [
        "is_author": post.isAuthor,
        "has_comments": post.commentCount > 0
      ]
    )
  }

  /// Match Ara's post layout: wide regular-size displays get two panes;
  /// phones in landscape retain one scrolling column.
  private var usesPanes: Bool {
    horizontalSizeClass == .regular
      && verticalSizeClass == .regular
      && viewport.width > viewport.height
      && viewport.width >= FeedPostPaneWidth.post + FeedPostPaneWidth.comments
  }

  private func column(@ViewBuilder content: () -> some View) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16, content: content)
        // Keeps the last comment off the comment field.
        .padding(.bottom)
        .contentWidth()
    }
    .holdsPosition(for: spotlight)
  }

  /// Scrolls to the comment the post was opened for and highlights it, if it's here.
  private func showTargetComment(proxy: ScrollViewProxy) {
    guard let target = commentTarget, target.postID == post.id,
          viewModel.comments.contains(where: { comment in
            comment.id == target.commentID || comment.replies.contains { $0.id == target.commentID }
          })
    else { return }
    commentTarget = nil
    spotlight.show(target.commentID, reduceMotion: reduceMotion) { animation in
      withAnimation(animation) {
        proxy.scrollTo(target.commentID, anchor: .center)
      }
    }
  }

  private var postSection: some View {
    FeedPostRow(post: $post, onPostDeleted: nil, onComment: {
      viewModel.targetComment = nil
      isWritingCommentFocusState = true
    }, showFullContent: true)
  }

  @ViewBuilder
  private var commentsSection: some View {
    FeedCommentsSection(
      state: viewModel.state,
      comments: $viewModel.comments,
      commentCount: post.commentCount,
      showsLeadingDivider: !usesPanes,
      highlightedCommentID: spotlight.highlightedID,
      onReply: { comment in
        viewModel.targetComment = comment
        isWritingCommentFocusState = true
      }
    )

    // Give the last comment enough space below it to scroll to the top
    // while replying, including when comments occupy their own pane.
    if replyScrollTargetID != nil {
      Color.clear
        .containerRelativeFrame(.vertical)
    }
  }

  private var moreMenu: some View {
    Menu(String(localized: "More", bundle: .module), systemImage: "ellipsis") {
      Button(String(localized: "Translate", bundle: .module), systemImage: "translate") { showTranslateSheet = true }
      Divider()
      if post.isAuthor {
        Button(String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) {
          showDeleteConfirmation = true
        }
      } else {
        Menu(String(localized: "Report", bundle: .module), systemImage: "exclamationmark.triangle.fill") {
          ForEach(FeedReportType.allCases) { reason in
            Button(reason.description) {
              Task {
                await viewModel.reportPost(postID: post.id, reason: reason)
              }
            }
          }
        }
      }
    }
    .confirmationDialog(String(localized: "Delete Post", bundle: .module), isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
      Button(String(localized: "Delete", bundle: .module), role: .destructive) {
        Task {
          do {
            try await onDelete?()
            dismiss()
          } catch {
            logger.error("Failed to delete post: \(error.localizedDescription, privacy: .public)")
            viewModel.alertState = .init(
              title: String(localized: "Unable to delete post.", bundle: .module),
              message: error.localizedDescription
            )
            viewModel.isAlertPresented = true
          }
        }
      }
      Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
    } message: {
      Text("Are you sure you want to delete this post?", bundle: .module)
    }
  }

  private func inputBar(proxy: ScrollViewProxy) -> some View {
    FeedCommentInputBar(
      text: $viewModel.text,
      isAnonymous: $viewModel.isAnonymous,
      targetComment: $viewModel.targetComment,
      isFocused: $isWritingCommentFocusState,
      isSubmitting: viewModel.isSubmittingComment,
      onSubmit: {
        Task {
          if let uploadedComment = await viewModel.submitComment(postID: post.id, replyingTo: viewModel.targetComment) {
            post.commentCount += 1
            viewModel.targetComment = nil
            isWritingCommentFocusState = false

            withAnimation(.spring) {
              proxy.scrollTo(uploadedComment.id, anchor: .center)
            }
          }
        }
      }
    )
    // The centred column crosses the hinge when half folded, splitting the
    // comment field across it.
    .avoidingFold()
  }

}

#if DEBUG
// MARK: - Previews

// IGNORES COMMENT COUNT BEING WRONG SINCE THEY ARE NOT BEING COUNTED DYNAMICALLY BASED ON ACTUAL COMMENTS. IT IS BEING PULLED FROM POST META DATA.

#Preview("Post Detail") {
  @Previewable @State var spoilerContents = SpoilerContents()
  let _ = Container.setupFeedPreview()
  NavigationStack {
    FeedPostView(post: .constant(FeedPost.mock), onDelete: nil)
      .environment(spoilerContents)
  }
}

#Preview("With Comments") {
  @Previewable @State var spoilerContents = SpoilerContents()
  let _ = Container.setupFeedPreview()
  NavigationStack {
    FeedPostView(post: .constant(FeedPost.mockList[6]), onDelete: nil)
      .environment(spoilerContents)
  }
}

#Preview("Wide Post Detail", traits: .fixedLayout(width: 1024, height: 700)) {
  @Previewable @State var spoilerContents = SpoilerContents()
  let _ = Container.setupFeedPreview()
  NavigationStack {
    FeedPostView(post: .constant(FeedPost.mockList[6]), onDelete: nil)
      .environment(spoilerContents)
  }
  .environment(\.horizontalSizeClass, .regular)
  .environment(\.verticalSizeClass, .regular)
}

#Preview("Author Post") {
  @Previewable @State var spoilerContents = SpoilerContents()
  let _ = Container.setupFeedPreview()
  NavigationStack {
    FeedPostView(post: .constant(FeedPost.mockList[0]), onDelete: {})
      .environment(spoilerContents)
  }
}
#endif
