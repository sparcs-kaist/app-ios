//
//  CafeteriaMenuView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain

/// A cafeteria's whole day down a line, breakfast to dinner. Meals that are over fade.
struct CafeteriaMenuView: View {
  let menu: CafeteriaMenu

  var body: some View {
    TimelineView(.everyMinute) { context in
      VStack(alignment: .leading, spacing: 0) {
        ForEach(menu.meals) { meal in
          CafeteriaMealRow(
            meal: meal,
            phase: MealPhase(of: meal, at: context.date),
            isLast: meal.kind == menu.meals.last?.kind
          )
        }
      }
    }
  }
}

private struct CafeteriaMealRow: View {
  let meal: CafeteriaMeal
  let phase: MealPhase
  let isLast: Bool

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: meal.kind.symbolName)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(phase == .past ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
        .frame(width: 30, height: 30)
        .background(phase == .past ? AnyShapeStyle(.quaternary) : AnyShapeStyle(tint.gradient), in: .circle)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 10) {
        heading
        ForEach(meal.courses) { course in
          CafeteriaCourseView(course: course)
        }
        ForEach(meal.notes, id: \.self) { note in
          Text(note)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(.bottom, isLast ? 0 : 22)
    }
    .background(alignment: .topLeading) {
      if !isLast {
        // From this meal's circle down to the next one's.
        Rectangle()
          .fill(.quaternary)
          .frame(width: 2)
          .padding(.top, 34)
          .padding(.bottom, 4)
          .padding(.leading, 14)
      }
    }
    .opacity(phase == .past ? 0.6 : 1)
  }

  private var heading: some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack(spacing: 6) {
        Text(meal.kind.title)
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        if phase == .serving {
          Text("Serving Now", bundle: .module)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.green, in: .capsule)
        }
      }
      if let serving = meal.serving {
        Text("\(serving.opens.minutesAsTimeText) – \(serving.closes.minutesAsTimeText)", bundle: .module)
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
      }
    }
  }

  private var tint: Color {
    switch meal.kind {
    case .breakfast: .orange
    case .lunch: .blue
    case .dinner: .indigo
    }
  }
}

/// A course by its main dishes and price, with everything else it comes with underneath.
private struct CafeteriaCourseView: View {
  let course: CafeteriaCourse

  var body: some View {
    let dishes = CourseDishes(course)
    VStack(alignment: .leading, spacing: 4) {
      if course.name != nil || course.isSoldOut {
        HStack(alignment: .firstTextBaseline) {
          if let name = course.name {
            Text(name)
              .foregroundStyle(.secondary)
          }
          if course.isSoldOut {
            Text("Sold Out", bundle: .module)
              .foregroundStyle(.red)
          }
        }
        .font(.caption.weight(.semibold))
      }
      HStack(alignment: .firstTextBaseline) {
        Text(dishes.headline.joined(separator: ", "))
          .font(.subheadline.weight(.semibold))
          .strikethrough(course.isSoldOut)
        Spacer(minLength: 8)
        if let price = course.price {
          Text(price.wonText)
            .font(.subheadline.weight(.semibold).monospacedDigit())
        }
      }
      if !dishes.rest.isEmpty {
        Text(dishes.rest.joined(separator: " · "))
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      if let calories = course.calories {
        Text("\(calories) kcal", bundle: .module)
          .font(.caption)
          .foregroundStyle(.tertiary)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14, style: .continuous))
    .accessibilityElement(children: .combine)
  }
}

private enum MealPhase {
  case past, serving, upcoming

  /// A meal without hours never counts as over.
  init(of meal: CafeteriaMeal, at date: Date) {
    guard let serving = meal.serving else {
      self = .upcoming
      return
    }
    let time = Calendar.current.dateComponents([.hour, .minute], from: date)
    let minutes = (time.hour ?? 0) * 60 + (time.minute ?? 0)
    self = minutes < serving.opens ? .upcoming : minutes < serving.closes ? .serving : .past
  }
}

/// A course's dishes, the ones it is chosen for first. The cafeterias send one flat list, usually
/// starting with the rice, so this goes by how Korean dishes are named; an unusual name may land
/// on the wrong side.
private struct CourseDishes {
  /// The soup and the main dish, or whichever two dishes are nearest to that.
  let headline: [String]
  let rest: [String]

  init(_ course: CafeteriaCourse) {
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
    ["김치", "깍두기", "샐러드", "단무지", "도시락김", "장아찌", "무침", "겉절이", "숭늉", "누룽지", "녹차"]
      .contains { dish.contains($0) }
  }
}

#Preview {
  let course = { (id: String, name: String?, dishes: [String], price: Int, isSoldOut: Bool) in
    CafeteriaCourse(id: id, name: name, dishes: dishes, price: price, calories: 950, isSoldOut: isSoldOut)
  }
  ScrollView {
    CafeteriaMenuView(menu: CafeteriaMenu(placeID: "west", date: .now, meals: [
      CafeteriaMeal(kind: .breakfast, serving: .init(opens: 480, closes: 570), courses: [
        course("b", nil, ["백미밥", "사골떡국", "소세지야채볶음", "비타장아찌", "도시락김", "배추김치"], 3700, false)
      ]),
      CafeteriaMeal(kind: .lunch, serving: .init(opens: 690, closes: 810), courses: [
        course("l1", nil, ["백미밥", "돈육김치찌개", "허브솔트닭구이", "어묵콩나물찜", "배추김치"], 5500, false),
        course("l2", "일품", ["차돌부추짬뽕", "추가밥", "탕수육&소스", "단무지"], 6500, true)
      ]),
      CafeteriaMeal(kind: .dinner, serving: nil, courses: [], notes: ["운영 없음"])
    ]))
    .padding()
  }
}
