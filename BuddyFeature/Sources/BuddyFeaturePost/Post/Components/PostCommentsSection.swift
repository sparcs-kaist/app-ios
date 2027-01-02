//
//  PostCommentsSection.swift
//  soap
//
//  Created by Codex on 13/02/2026.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared

struct PostCommentsSection: View {
  @Binding var comments: [AraPostComment]

  let onReply: (AraPostComment) -> Void
  let onCommentDeleted: () -> Void
  let onEdit: (AraPostComment) -> Void
  let onUpvote: (Binding<AraPostComment>) async -> Void
  let onDownvote: (Binding<AraPostComment>) async -> Void
  let onReport: (Int, AraContentReportType) async throws -> Void
  let onDeleteComment: (Binding<AraPostComment>) async -> Void
  let onSetAuthorBlocked: (AraPostAuthor, Bool) async -> Void
  /// Separates an empty section from the post above it; off when the comments have a pane of their own.
  var showsTopDivider = true
  /// The comment a notification opened, tinted for a moment.
  var highlightedCommentID: Int? = nil

  var body: some View {
    VStack(spacing: 16) {
      if comments.isEmpty {
        if showsTopDivider {
          Divider()
        }
        ContentUnavailableView(
          String(localized: "No one has commented yet.", bundle: .module),
          systemImage: "text.bubble",
          description: Text("Be the first one to share your thoughts.", bundle: .module)
        )
        .scaleEffect(0.8)
      } else {
        ForEach($comments) { $comment in
          VStack(spacing: 12) {
            commentCell(comment: $comment, isThreaded: false, spacingBelow: comment.comments.isEmpty ? 16 : 12)
              .id(comment.id)

            ForEach($comment.comments) { $thread in
              commentCell(comment: $thread, isThreaded: true, spacingBelow: thread.id == comment.comments.last?.id ? 16 : 12)
                .id(thread.id)
            }
          }
        }
      }
    }
  }

  /// `spacingBelow` is the gap to the next comment's divider, which ends this one's row.
  private func commentCell(comment: Binding<AraPostComment>, isThreaded: Bool, spacingBelow: CGFloat) -> some View {
    PostCommentCell(
      comment: comment,
      isThreaded: isThreaded,
      onComment: {
        onReply(comment.wrappedValue)
      },
      onDelete: {
        onCommentDeleted()
      },
      onEdit: {
        onEdit(comment.wrappedValue)
      },
      onUpvote: {
        await onUpvote(comment)
      },
      onDownvote: {
        await onDownvote(comment)
      },
      onReport: { type in
        try await onReport(comment.wrappedValue.id, type)
      },
      onDeleteComment: {
        await onDeleteComment(comment)
      },
      // Not for one's own comments, nor authors Ara doesn't let be blocked.
      onSetAuthorBlocked: comment.wrappedValue.isMine == true || comment.wrappedValue.author.blockableUserID == nil
        ? nil
        : { blocked in await onSetAuthorBlocked(comment.wrappedValue.author, blocked) }
    )
    // Each comment starts with its divider. `PostColumn` pads the sides by 16.
    .commentHighlight(
      comment.wrappedValue.id == highlightedCommentID,
      outsets: EdgeInsets(top: 0, leading: 16, bottom: spacingBelow, trailing: 16)
    )
  }
}
