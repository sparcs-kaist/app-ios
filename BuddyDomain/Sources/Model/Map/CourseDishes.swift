//
//  CourseDishes.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Foundation

/// A course's dishes, the ones it is chosen for first. The cafeterias send one flat list, usually
/// starting with the rice, so this goes by how Korean dishes are named; an unusual name may land
/// on the wrong side.
public struct CourseDishes: Sendable {
  /// The soup and the main dish, or whichever two dishes are nearest to that.
  public let headline: [String]
  public let rest: [String]

  public init(_ course: CafeteriaCourse) {
    let dishes = course.dishes
    let notable = dishes.filter { !Self.isPlainRice($0) && (Self.isSoup($0) || !Self.isSide($0)) }
    let headline = Array((notable.isEmpty ? dishes : notable).prefix(2))
    self.headline = headline.map(Self.name)
    rest = dishes.filter { !headline.contains($0) }.map(Self.name)
  }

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
