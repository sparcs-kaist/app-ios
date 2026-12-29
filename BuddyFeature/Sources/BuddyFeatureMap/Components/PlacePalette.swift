//
//  PlacePalette.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import UIKit
import BuddyDomain

/// The colours of a kind of place, measured from Apple Maps: its marker, and its name, which is a
/// darker shade of the marker on a light map and a brighter one on a dark map.
struct PlacePalette {
  let marker: UIColor
  let label: UIColor
  let darkLabel: UIColor

  private init(_ marker: Int, label: Int, darkLabel: Int) {
    self.marker = UIColor(hex: marker)
    self.label = UIColor(hex: label)
    self.darkLabel = UIColor(hex: darkLabel)
  }

  static let food = PlacePalette(0xF8812A, label: 0xAD470D, darkLabel: 0xFAAD6C)
  static let shop = PlacePalette(0xF0A500, label: 0x8F6900, darkLabel: 0xF6DF72)
  static let education = PlacePalette(0x8F5F45, label: 0x7D5849, darkLabel: 0xDDB9A3)
  static let outdoors = PlacePalette(0x16A642, label: 0x1C813B, darkLabel: 0x7DE08B)
  static let arts = PlacePalette(0xE04FA8, label: 0xB83882, darkLabel: 0xF88DD5)
  static let landmark = PlacePalette(0x5C72CC, label: 0x4965B9, darkLabel: 0xA9B8F5)
  static let lodging = PlacePalette(0x8C4DD1, label: 0x7A41BA, darkLabel: 0xCBA6F5)
  static let transit = PlacePalette(0x2B7DEB, label: 0x1F62C2, darkLabel: 0x8DC0FA)
  static let health = PlacePalette(0xEB4B50, label: 0xBC2F36, darkLabel: 0xFF9C9C)
  static let plain = PlacePalette(0x767D8C, label: 0x5A5D70, darkLabel: 0xB4BCC2)
}

extension CampusPlaceCategory {
  var palette: PlacePalette {
    switch self {
    case .cafe, .cafeteria, .restaurant: .food
    case .store, .printShop: .shop
    case .academicBuilding, .library: .education
    case .sportsField: .outdoors
    case .theater: .arts
    case .gate: .landmark
    case .dormitory: .lodging
    case .parking, .olevStop: .transit
    case .hospital: .health
    case .building, .postOffice, .other: .plain
    }
  }
}

private extension UIColor {
  convenience init(hex: Int) {
    self.init(
      red: CGFloat(hex >> 16 & 0xFF) / 255,
      green: CGFloat(hex >> 8 & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}
