//
//  CommentSpotlight.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import SwiftUI

/// Scrolls to a comment and highlights it for a moment, such as the one a notification is about.
@MainActor
@Observable
public final class CommentSpotlight<ID: Hashable & Sendable> {
  /// The comment highlighted now.
  public private(set) var highlightedID: ID?

  /// Brings the comment on screen, in the given animation.
  @ObservationIgnored private var scroll: ((Animation?) -> Void)?
  /// How to follow the comment when the content above it resizes; `nil` leaves it alone.
  @ObservationIgnored private var following: Following?
  @ObservationIgnored private var task: Task<Void, Never>?

  private enum Following {
    case scrolling(Animation?)
    case holding
  }

  public init() {}

  /// Shows a comment that has loaded: scrolls to it, then fades a tint in and out.
  public func show(_ id: ID, reduceMotion: Bool, scroll: @escaping (Animation?) -> Void) {
    task?.cancel()
    following = nil
    self.scroll = scroll
    highlightedID = nil
    task = Task { [weak self] in
      do {
        // The post may still be sliding in; two movements at once look like a jump.
        try await Task.sleep(for: .milliseconds(400))
        // Even from start to stop, unlike a spring, which lurches over a long distance.
        let animation: Animation? = reduceMotion ? nil : .easeInOut(duration: 0.55)
        self?.following = .scrolling(animation)
        self?.scroll?(animation)
        try await Task.sleep(for: .milliseconds(600))
        if self?.following != nil { self?.following = .holding }
        // Once it has stopped, so the tint doesn't appear on a moving row.
        withAnimation(.easeInOut(duration: 0.3)) { self?.highlightedID = id }
        try await Task.sleep(for: .milliseconds(1_300))
        withAnimation(.easeInOut(duration: 0.5)) { self?.highlightedID = nil }
        // The post's images may still be loading above it.
        try await Task.sleep(for: .seconds(2))
        self?.release()
      } catch {}
    }
  }

  /// Leaves the scroll position alone from here on, such as once the person scrolls.
  public func release() {
    following = nil
    scroll = nil
  }

  fileprivate func contentResized() {
    switch following {
    case .scrolling(let animation): scroll?(animation)
    // In place at once, so the comment appears not to move.
    case .holding: scroll?(nil)
    case nil: break
    }
  }
}

public extension View {
  /// Keeps the comment being shown in place while the post above it loads, until the person
  /// scrolls. Goes on the scroll view that holds the comments or the post.
  func holdsPosition<ID>(for spotlight: CommentSpotlight<ID>) -> some View {
    onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, _ in
      spotlight.contentResized()
    }
    .onScrollPhaseChange { _, phase in
      if phase == .tracking || phase == .interacting { spotlight.release() }
    }
  }

  /// Tints a comment's whole row while it's the one being shown. `outsets` reach from the comment
  /// to the row's edges. Drawn behind it, so nothing moves.
  func commentHighlight(_ isHighlighted: Bool, outsets: EdgeInsets) -> some View {
    background {
      Color.accentColor.opacity(0.15)
        .padding(EdgeInsets(
          top: -outsets.top, leading: -outsets.leading, bottom: -outsets.bottom, trailing: -outsets.trailing
        ))
        .opacity(isHighlighted ? 1 : 0)
    }
  }
}
