//
//  PinnedPlacesDTO.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 31/12/2026.
//

import Foundation

struct PinnedPlacesDTO: Decodable {
  /// Whose list it is.
  let userID: String
  let placeIDs: [String]
  /// Nil when the user has never saved a list.
  let updatedAt: String?

  enum CodingKeys: String, CodingKey {
    case userID = "user_id"
    case placeIDs = "place_ids"
    case updatedAt = "updated_at"
  }
}
