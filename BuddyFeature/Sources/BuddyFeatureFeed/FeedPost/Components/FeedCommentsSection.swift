//
//  FeedCommentsSection.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 24/08/2025.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// The comments list: loading placeholders, an empty placeholder, the loaded
/// comment tree, or an error state.
struct FeedCommentsSection: View {
  let state: FeedPostViewModel.ViewState
  @Binding var comments: [FeedComment]
  let commentCount: Int
  /// Separates the comments from the post above them; off when nothing sits
  /// above, like in the comments column beside the feed.
  var showsLeadingDivider: Bool = true
  /// The comment a notification opened, tinted for a moment.
  var highlightedCommentID: String? = nil
  let onReply: (FeedComment) -> Void

  var body: some View {
    switch state {
    case .loading:
      VStack(alignment: .leading, spacing: 16) {
        if showsLeadingDivider {
          Divider()
            .padding(.horizontal)
        }

        Text("\(commentCount) comments", bundle: .module)
          .font(.headline)
          .padding(.horizontal)

        let placeholders = FeedComment.mockList.prefix(4)
        ForEach(placeholders) { comment in
          FeedCommentRow(comment: .constant(comment), isReply: false, onReply: nil)
            .padding(.horizontal)
            .redacted(reason: .placeholder)

          if comment.id != placeholders.last?.id {
            Divider()
              .padding(.horizontal)
          }
        }
      }
    case .loaded where comments.isEmpty:
      VStack(spacing: 16) {
        if showsLeadingDivider {
          Divider()
            .padding(.horizontal)
        }

        ContentUnavailableView(
          String(localized: "No one has commented yet.", bundle: .module),
          systemImage: "text.bubble",
          description: Text("Be the first one to share your thoughts.", bundle: .module)
        )
        .scaleEffect(0.8)
      }
    case .loaded:
      // Not lazy: a reply that hasn't been laid out can't be scrolled to.
      VStack(alignment: .leading, spacing: 16) {
        if showsLeadingDivider {
          Divider()
            .padding(.horizontal)
        }

        Text("\(commentCount) comments", bundle: .module)
          .font(.headline)
          .padding(.horizontal)
          .contentTransition(.numericText(value: Double(commentCount)))
          .animation(.spring, value: commentCount)

        ForEach($comments) { $comment in
          FeedCommentRow(comment: $comment, isReply: false, onReply: {
            onReply(comment)
          })
          .padding(.horizontal)
          .commentHighlight(comment.id == highlightedCommentID, outsets: EdgeInsets(
            // Up to the divider, or halfway to the title; down to the divider, or halfway to the replies.
            top: comment.id == comments.first?.id ? 8 : 16,
            leading: 0,
            bottom: comment.replies.isEmpty ? 16 : 8,
            trailing: 0
          ))
          .id(comment.id)

          if !comment.replies.isEmpty {
            VStack(spacing: 12) {
              ForEach($comment.replies) { $reply in
                FeedCommentRow(comment: $reply, isReply: true, onReply: nil)
                  .padding(.horizontal)
                  .commentHighlight(reply.id == highlightedCommentID, outsets: EdgeInsets(
                    // Halfway to its neighbours, or down to the divider.
                    top: reply.id == comment.replies.first?.id ? 8 : 6,
                    leading: 0,
                    bottom: reply.id == comment.replies.last?.id ? 16 : 6,
                    trailing: 0
                  ))
                  .id(reply.id)
              }
            }
          }

          if comment.id != comments.last?.id {
            Divider()
              .padding(.horizontal)
          }
        }
      }
      .animation(.spring, value: comments.map(\.id))
    case .error(let message):
      ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "text.bubble", description: Text(message))
        .scaleEffect(0.8)
    }
  }
}
