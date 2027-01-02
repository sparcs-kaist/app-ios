//
//  PlacePresentationTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import Testing
import BuddyDomain
@testable import BuddyFeatureMap

@Suite("How places are written")
struct PlacePresentationTests {
  @Test("Only the first number of several is called, without its extension", arguments: [
    ("042-350-2114", "tel:0423502114"),
    ("042-350-2114, 2115", "tel:0423502114"),
    ("042-350-2114~5", "tel:0423502114"),
    ("042-350-2114 / 042-350-2115", "tel:0423502114"),
    ("042-350-2114 (내선 3)", "tel:0423502114"),
    ("(042) 350-2114", "tel:0423502114"),
    ("Tel. +82 42 350 2114", "tel:+82423502114"),
    ("없음", nil)
  ])
  func phoneURL(written: String, called: String?) {
    let place = CampusPlace(
      id: "a", name: "A", nameKo: "가", category: .library, latitude: 0, longitude: 0, phoneNumber: written
    )
    #expect(place.phoneURL?.absoluteString == called)
  }

  @Test("Names keep what the map's fonts can draw", arguments: [
    ("KAIST 메타융합관 Ⅱ", "KAIST 메타융합관 Ⅱ"), ("카페 ☕️", "카페 "), ("Café “N1”", "Café “N1”")
  ])
  func drawableName(name: String, drawn: String) {
    #expect(name.drawableOnMap == drawn)
  }
}
