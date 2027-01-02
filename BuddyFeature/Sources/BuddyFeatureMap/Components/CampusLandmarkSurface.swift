//
//  CampusLandmarkSurface.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import simd

/// How a part of a landmark is drawn, which its names in the model decide.
///
/// The rules go with `CampusLandmarkLayer.shaders`, and are the same in Buddy Map Admin's preview.
struct CampusLandmarkSurface {
  /// Numbered as the shader knows them.
  enum Look: Float {
    case other, bronze, glass, clinicPane, administrationRoof, clinicSolar, libraryStacks, coatedBlue
    case e9Panel, e9Grout, e9End, e9Paving, e9Deck, e9Columns, e9Lobby, e9GridWall, e9Rooms
    case designPane, designArcade, designLouvre, designSteel
  }

  let color: SIMD3<Float>
  /// Coloured by the model's own texture.
  let isTextured: Bool
  let isGlass: Bool
  /// Only seen through glass.
  let isInside: Bool
  let isLamp: Bool
  let hasBakedLight: Bool
  /// An outer wall: seen from inside, its back is the room's plaster.
  let isShell: Bool
  /// Relief comes from the model's own normal map.
  let isCarved: Bool
  /// The material texture, whose colour is under the same name with `-finish`.
  let material: String?
  let sheen: Float
  let look: Look
  let finish: Float
  /// Corner to corner.
  let size: Float

  static func surfaces(of header: CampusLandmarkModel.Header, id: String) -> [Self] {
    let id = id.lowercased()
    let names = Set(header.meshes.map(\.name))
    let isRebuiltE9 = id == "e9" && names.isSuperset(of: ["lattice_white", "box_brown"])
    return header.meshes.map { mesh in
      let name = mesh.name
      let materialName = mesh.material ?? name
      let material = materials[materialName]
      let isInside = name.hasPrefix("interior_")
      let isCarved = name == "statue_granite" && header.normalMap != nil
      let finish: Float = if isCarved {
        9
      } else if id == "e9", !isRebuiltE9, name == "interior_furnishings" {
        6
      } else {
        finishes[name] ?? 0
      }
      return Self(
        color: mesh.coloured || mesh.baseType == 2 || isInside ? .one
          : mesh.baseType == 1 && mesh.colour.count >= 3 ? SIMD3(mesh.colour[0], mesh.colour[1], mesh.colour[2]) : [0.8, 0.8, 0.78],
        isTextured: mesh.baseType == 2 && !isInside,
        isGlass: [name, mesh.sub, materialName].contains { $0.localizedCaseInsensitiveContains("glass") }
          || name == "skylight_dark" || name == "canopy_glazing",
        isInside: isInside,
        isLamp: name == "interior_lamps" || name == "opal",
        hasBakedLight: mesh.hasBake,
        isShell: shells.contains(name),
        isCarved: isCarved,
        material: material,
        sheen: material == "metal" || polished.contains(materialName) ? 0.16 : material == "stone" ? 0.045 : 0,
        look: (isRebuiltE9 ? rebuiltE9[name] : nil) ?? looks[id]?[name] ?? .other,
        finish: finish,
        size: mesh.size
      )
    }
  }

  // MARK: - Names

  /// E9 as remodelled; the first model used some of these names for other things.
  private static let rebuiltE9: [String: Look] = [
    "lattice_white": .e9GridWall, "interior_furnishings": .e9Rooms, "box_brown": .e9Panel, "box_joint": .e9Grout,
    "glass_box": .e9End, "stone_paving": .e9Paving, "deck_wood": .e9Deck, "concrete_panel": .e9Columns, "glass_lobby": .e9Lobby
  ]

  private static let looks: [String: [String: Look]] = [
    "n25-1": [
      "glass_dark": .designPane, "arcade_stone": .designArcade, "blade_steel": .designLouvre,
      "window_frame": .designSteel, "steel_black": .designSteel
    ],
    "e9": ["brown_panel": .bronze, "bronze_return": .bronze, "glass_hall": .glass, "interior_furnishings": .libraryStacks],
    "n3": ["glass_blue": .coatedBlue],
    "e21": ["glass_teal": .clinicPane, "glass_clinic": .clinicPane, "glass_clinic_dark": .clinicPane, "clinic_pv": .clinicSolar],
    "e14": ["roof_grey": .administrationRoof]
  ]

  private static let materials = [
    "brick_screen": "screen", "brick": "brick",
    "metal_silver": "metal", "brown_panel": "metal", "alu_panel": "metal", "panel_white": "metal",
    "stone_cream": "stone", "granite": "stone", "granite_rough": "stone", "granite_sign": "stone", "tile_white": "stone"
  ]

  private static let polished: Set = [
    "rolled_aluminium", "folded_screen", "bronze_return", "canopy_folding", "pv_frame", "terrace_metal", "flashed_sill",
    "alu_panel", "ridge_terracotta", "louver_alu", "curtain_mullion", "E14_satin", "E14_pin", "E14_rod", "E14_flash", "E14_louvre"
  ]

  private static let shells: Set = [
    "brick", "stone_cream", "alu_panel", "cement_white", "wall_old", "brown_panel", "concrete_band", "concrete_white"
  ]

  private static let finishes: [String: Float] = [
    "roof": 1, "roof_metal": 2, "roof_dark": 2, "roof_grey": 3, "roof_white": 3, "terrace_grey": 3,
    "stone_cream": 4, "panel_white": 4, "tile_white": 4, "concrete_white": 4, "alu_panel": 4,
    "glass_teal": 5, "glass_bronze": 5, "glass_blue": 5, "glass_office": 5, "glass_lobby": 5, "glass_base": 5,
    "glass_portico": 5, "glass_shopfront": 5, "glass_dark": 5, "glass_window": 5, "glass_pale": 5, "glass_atrium": 5,
    "brick": 7, "brick_arch_return": 7, "brick_screen": 8, "facade_solid": 10, "facade_glass": 10, "sign_glow_glass": 11
  ]
}
