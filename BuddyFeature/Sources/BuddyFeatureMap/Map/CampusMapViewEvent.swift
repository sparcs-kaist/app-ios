//
//  CampusMapViewEvent.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import BuddyDomain

/// What people use the map for. Never which place it was, or what they searched for: together those
/// would say where someone is and goes.
enum CampusMapViewEvent: Event {
  case placeOpened(CampusPlaceCategory)
  case searchOpened
  case searchResultOpened
  case filterSelected(CampusPlaceFilter)
  case locationButtonTapped
  case directionsOpened
  case directionsFound(CampusTravelMode)
  case placePinned
  case placeUnpinned
  case placeRated
  case reviewPosted(photoCount: Int)
  case reviewDeleted
  case reviewReported
  case reviewUpvoteToggled(isOn: Bool)
  case phoneTapped
  case websiteOpened

  var source: String { "CampusMapView" }

  var name: String {
    switch self {
    case .placeOpened: "map_place_opened"
    case .searchOpened: "map_search_opened"
    case .searchResultOpened: "map_search_result_opened"
    case .filterSelected: "map_filter_selected"
    case .locationButtonTapped: "map_location_button_tapped"
    case .directionsOpened: "map_directions_opened"
    case .directionsFound: "map_directions_found"
    case .placePinned: "map_place_pinned"
    case .placeUnpinned: "map_place_unpinned"
    case .placeRated: "map_place_rated"
    case .reviewPosted: "map_review_posted"
    case .reviewDeleted: "map_review_deleted"
    case .reviewReported: "map_review_reported"
    case .reviewUpvoteToggled: "map_review_upvote_toggled"
    case .phoneTapped: "map_phone_tapped"
    case .websiteOpened: "map_website_opened"
    }
  }

  var parameters: [String: Any] {
    var parameters: [String: Any] = ["source": source]
    switch self {
    case .placeOpened(let category): parameters["category"] = category.rawValue
    case .filterSelected(let filter): parameters["filter"] = filter.rawValue
    case .directionsFound(let mode): parameters["mode"] = mode.rawValue
    case .reviewPosted(let photoCount): parameters["photo_count"] = photoCount
    case .reviewUpvoteToggled(let isOn): parameters["is_on"] = isOn ? 1 : 0
    default: break
    }
    return parameters
  }
}
