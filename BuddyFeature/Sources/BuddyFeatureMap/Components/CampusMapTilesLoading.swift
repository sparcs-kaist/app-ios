//
//  CampusMapTilesLoading.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import SwiftUI
import BuddyDomain
import Factory

extension View {
  /// Loads the tiles of a small map that is part of another screen. Without a connection it keeps
  /// trying, less often each time, as such a map has no button for it: a form may scroll from it.
  func loadsCampusMapTiles(into tiles: Binding<CampusMapTiles?>, hasFailed: Binding<Bool>) -> some View {
    modifier(CampusMapTilesLoading(tiles: tiles, hasFailed: hasFailed))
  }
}

private struct CampusMapTilesLoading: ViewModifier {
  @Binding var tiles: CampusMapTiles?
  @Binding var hasFailed: Bool
  @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  private static let firstWait: Duration = .seconds(3)
  private static let longestWait: Duration = .seconds(60)

  func body(content: Content) -> some View {
    content.task {
      var wait = Self.firstWait
      while tiles == nil, !Task.isCancelled {
        // The saved map is there at once, with or without a connection.
        if let saved = await campusMapRepository?.savedMap() {
          tiles = saved.tiles
        } else {
          tiles = try? await campusMapRepository?.fetchTiles()
        }
        guard tiles == nil, !Task.isCancelled else { break }
        hasFailed = true
        try? await Task.sleep(for: wait)
        wait = min(wait * 2, Self.longestWait)
      }
      if tiles != nil { hasFailed = false }
    }
  }
}
