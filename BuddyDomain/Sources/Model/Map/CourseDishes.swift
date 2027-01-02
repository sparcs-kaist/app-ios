//
//  CourseDishes.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Foundation

/// A course's dishes, the ones it is chosen for first. The cafeterias send one flat list, usually
/// starting with the rice, so this goes by how dishes are named in Korean or in English; an unusual
/// name may land on the wrong side.
public struct CourseDishes: Sendable {
  /// The soup and the main dish, or whichever two dishes are nearest to that.
  public let headline: [String]
  public let rest: [String]

  public init(_ course: CafeteriaCourse) {
    let dishes = course.dishes
    // A menu that isn't translated is in Korean whatever language was asked for.
    let isKorean = dishes.contains { $0.contains(/\p{Hangul}/) }
    let name = isKorean ? Self.name : EnglishDish.name
    let notable = dishes.filter { dish in
      guard isKorean else { return EnglishDish(dish).isNotable }
      return !Self.isPlainRice(dish) && (Self.isSoup(dish) || !Self.isSide(dish))
    }
    let headline = Array((notable.isEmpty ? dishes : notable).prefix(2))
    self.headline = headline.map(name)
    rest = dishes.filter { !headline.contains($0) }.map(name)
  }

  // MARK: - Korean

  /// "[뚝] 묵은지감자탕" and "야채샐러드*드레싱" without the pot and the dressing.
  private static func name(of dish: String) -> String {
    var name = dish.split(separator: "*").first.map(String.init) ?? dish
    if let sauce = ["&소스", "/소스", "&드레싱", "&간장"].first(where: name.hasSuffix) {
      name.removeLast(sauce.count)
    }
    guard name.hasPrefix("["), let end = name.firstIndex(of: "]") else { return name }
    return name[name.index(after: end)...].trimmingCharacters(in: .whitespaces)
  }

  private static func isPlainRice(_ dish: String) -> Bool {
    let name = name(of: dish)
    return name.hasSuffix("밥") && name.count <= 3
  }

  private static func isSoup(_ dish: String) -> Bool {
    ["국", "탕", "찌개", "전골", "짬뽕", "국수"].contains { name(of: dish).hasSuffix($0) }
  }

  private static func isSide(_ dish: String) -> Bool {
    // 배추김치 is a side, but 김치볶음밥 isn't.
    let isKimchi = name(of: dish).split(separator: "/").contains { name in
      ["김치", "깍두기"].contains { name.trimmingCharacters(in: .whitespaces).hasSuffix($0) }
    }
    return isKimchi || ["샐러드", "단무지", "도시락김", "장아찌", "무침", "겉절이", "숭늉", "누룽지", "녹차"]
      .contains { dish.contains($0) }
  }
}

// MARK: - English

/// English names say what a dish is at the end, but before what it comes with: "Seasoned Acorn
/// Jelly with Kimchi" is no kimchi, and "Seafood Cutlet with Tartar Sauce" no sauce.
private struct EnglishDish {
  /// "[Hot Pot] Pork Gamjatang" and "Green Salad with Dressing" without the pot and the dressing.
  static func name(of dish: String) -> String {
    let name = dish.prefix { $0 != "*" }
      .replacing(/^\[.*?\]\s*/, with: "")
      .replacing(/\s*(&|with)\s+(sauce|dressing)$/.ignoresCase(), with: "")
      .trimmingCharacters(in: .whitespaces)
    return name.isEmpty ? dish : name
  }

  /// Lowercase words of each dish in "Steamed Rice / Fried Tofu Soup".
  private let parts: [[String]]
  private let isRiceWithSomething: Bool

  init(_ dish: String) {
    let name = Self.name(of: dish).lowercased().replacing(/\(.*?\)/, with: "")
    let base = name.prefix(upTo: name.firstRange(of: /\s(with|in)\s/)?.lowerBound ?? name.endIndex)
    parts = base.split(separator: "/").map { part in
      part.split { !$0.isLetter }.map(String.init)
    }
    .filter { !$0.isEmpty }
    isRiceWithSomething = base.endIndex != name.endIndex
  }

  var isNotable: Bool {
    !isPlainRice && (isSoup || !isSide)
  }

  /// "Steamed Rice / Barley Rice", but not "Rice with Black Bean Sauce" or "Curry Rice".
  private var isPlainRice: Bool {
    !isRiceWithSomething && parts.allSatisfy { $0.last == "rice" && Self.plainRice.isSuperset(of: $0) }
  }

  private var isSoup: Bool {
    parts.contains { Self.soups.contains($0.last ?? "") }
  }

  private var isSide: Bool {
    parts.contains { words in
      Self.sides.contains(words.last ?? "")
        || words.prefix(2).contains("seasoned")
        || words.contains("pickled")
        || words.starts(with: ["scorched", "rice"])
    }
  }

  private static let plainRice: Set = [
    "rice", "steamed", "white", "black", "brown", "barley", "multigrain", "mixed", "grain", "extra",
    "small", "portion", "of"
  ]
  private static let soups: Set = [
    "soup", "stew", "broth", "jjigae", "gamjatang", "gomtang", "galbitang", "jjamppong", "ramen"
  ]
  private static let sides: Set = [
    "kimchi", "kkakdugi", "salad", "pickles", "seaweed", "laver", "sheets", "scapes", "leaves", "stem",
    "stems", "tea", "sungnyung"
  ]
}
