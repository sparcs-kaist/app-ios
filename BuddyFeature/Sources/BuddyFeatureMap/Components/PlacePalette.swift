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
  /// The symbol's own colour, where white wouldn't do.
  let icon: UIColor?

  private init(_ marker: Int, label: Int, darkLabel: Int, icon: Int? = nil) {
    self.marker = UIColor(hex: marker)
    self.label = UIColor(hex: label)
    self.darkLabel = UIColor(hex: darkLabel)
    self.icon = icon.map { UIColor(hex: $0) }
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

  /// Measured from Google Maps.
  enum Google {
    static let food = PlacePalette(0xF4821F, label: 0xC4560E, darkLabel: 0xFFAE75)
    static let shop = PlacePalette(0x1A92F0, label: 0x1967BE, darkLabel: 0x84BFFF)
    static let outdoors = PlacePalette(0x1E9E68, label: 0x1B7A50, darkLabel: 0x74D3A4)
    static let arts = PlacePalette(0xAD70F1, label: 0x8A41CF, darkLabel: 0xCFA9FF)
    static let lodging = PlacePalette(0xEF48BC, label: 0xC42693, darkLabel: 0xFF93D9)
    static let parking = PlacePalette(0xB5C0FF, label: 0x4A54C8, darkLabel: 0xB5C0FF, icon: 0x3F49C4)
    static let transit = PlacePalette(0x3D6FE3, label: 0x2C59C4, darkLabel: 0x9BB8FF)
    static let health = PlacePalette(0xEE5A52, label: 0xC5321F, darkLabel: 0xFF9F96)
    static let plain = PlacePalette(0x6A7B87, label: 0x54646F, darkLabel: 0xAEBCC6)
  }

  /// OpenStreetMap's inks, which its symbols and names share.
  enum OpenStreetMap {
    static let food = PlacePalette(0xC77400, label: 0xA35F00, darkLabel: 0xF0AE56)
    static let shop = PlacePalette(0xAC39AC, label: 0x963096, darkLabel: 0xE48AE4)
    static let outdoors = PlacePalette(0x0D8517, label: 0x0B6F13, darkLabel: 0x6FD078)
    static let amenity = PlacePalette(0x734A08, label: 0x664207, darkLabel: 0xDDB67A)
    static let transport = PlacePalette(0x0083C4, label: 0x0074AE, darkLabel: 0x6CC6F5)
    static let health = PlacePalette(0xBF0000, label: 0xA80000, darkLabel: 0xFF8D8D)
    static let plain = PlacePalette(0x666666, label: 0x4F4F4F, darkLabel: 0xBDBDBD)
  }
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
    case .clinic, .pharmacy: .health
    case .building, .postOffice, .smokingArea, .other: .plain
    }
  }

  var googlePalette: PlacePalette {
    switch self {
    case .cafe, .cafeteria, .restaurant: PlacePalette.Google.food
    case .store, .printShop: PlacePalette.Google.shop
    case .sportsField: PlacePalette.Google.outdoors
    case .theater: PlacePalette.Google.arts
    case .dormitory: PlacePalette.Google.lodging
    case .parking: PlacePalette.Google.parking
    case .olevStop: PlacePalette.Google.transit
    case .clinic, .pharmacy: PlacePalette.Google.health
    case .academicBuilding, .library, .gate, .building, .postOffice, .smokingArea, .other: PlacePalette.Google.plain
    }
  }

  var openStreetMapPalette: PlacePalette {
    switch self {
    case .cafe, .cafeteria, .restaurant: PlacePalette.OpenStreetMap.food
    case .store, .printShop: PlacePalette.OpenStreetMap.shop
    case .sportsField: PlacePalette.OpenStreetMap.outdoors
    case .academicBuilding, .library, .theater, .postOffice: PlacePalette.OpenStreetMap.amenity
    case .dormitory, .parking, .olevStop: PlacePalette.OpenStreetMap.transport
    case .clinic, .pharmacy: PlacePalette.OpenStreetMap.health
    case .gate, .building, .smokingArea, .other: PlacePalette.OpenStreetMap.plain
    }
  }
}

extension UIColor {
  convenience init(hex: Int) {
    self.init(
      red: CGFloat(hex >> 16 & 0xFF) / 255,
      green: CGFloat(hex >> 8 & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}
