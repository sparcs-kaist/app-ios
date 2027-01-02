//
//  BoardListDestination.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

/// A screen the Boards list opens over the tab bar.
enum BoardListDestination: Identifiable {
  case board(AraBoard)
  /// Every post of a highlight section.
  case highlight(BoardHighlight)
  case post(AraPost)
  /// The post a link or notification opened, which the list keeps, as another may replace it.
  case linkedPost

  /// The same whichever it is, so a linked post takes the place of the screen that is open.
  var id: String { "screen" }
}

extension EnvironmentValues {
  /// Whether a post is being written on a screen of the Boards list, so a link doesn't close it.
  @Entry var isWritingPost: Binding<Bool> = .constant(false)
}
