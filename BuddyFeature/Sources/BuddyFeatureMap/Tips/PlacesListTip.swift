//
//  PlacesListTip.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import TipKit

/// Over the place cards on the map: the list of places is behind a pull that nothing else shows.
/// Gone for good once the list has been opened.
struct PlacesListTip: Tip {
  var title: Text { Text("See Places in a List", bundle: .module) }
  var message: Text? { Text("Pull the cards to the right to list your pinned and nearby places, and to reorder your pins.", bundle: .module) }
  var image: Image? { Image(systemName: "list.bullet") }
}
