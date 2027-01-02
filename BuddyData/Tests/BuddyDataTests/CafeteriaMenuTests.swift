//
//  CafeteriaMenuTests.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Foundation
import Testing
import BuddyDomain

struct CafeteriaMenuTests {
  @Test(arguments: [
    (["백미밥", "맑은미역국", "눈꽃치즈닭갈비", "배추김치"], ["맑은미역국", "눈꽃치즈닭갈비"]),
    (["스팸김치돈육덮밥", "추가밥", "계란후라이", "맑은미역국"], ["스팸김치돈육덮밥", "계란후라이"]),
    (["백미밥", "들기름미역국", "김치돈육볶음", "동부묵김무침", "맛김치"], ["들기름미역국", "김치돈육볶음"]),
    (["[뚝] 묵은지감자탕", "쌀밥", "배추김치/깍두기"], ["묵은지감자탕"]),
    (["백미밥", "배추김치"], ["백미밥", "배추김치"]),
    (["White Rice", "Clear Seaweed Soup", "Snowflake Cheese Spicy Stir-Fried Chicken", "kimchi", "Cabbage Salad & Dressing"],
     ["Clear Seaweed Soup", "Snowflake Cheese Spicy Stir-Fried Chicken"]),
    (["Rice with Black Bean Sauce", "Clear Tofu Soup", "Corn Salad", "Green Salad with Dressing"],
     ["Rice with Black Bean Sauce", "Clear Tofu Soup"]),
    (["[Hot Pot] Boneless Pork Gamjatang", "Steamed Rice", "Seasoned Acorn Jelly with Kimchi", "Radish Kimchi (Kkakdugi)"],
     ["Boneless Pork Gamjatang"]),
    (["Steamed Rice / Fried Tofu Soup", "Lettuce Wraps", "Fresh Napa Cabbage Kimchi"],
     ["Steamed Rice / Fried Tofu Soup", "Lettuce Wraps"]),
    (["Steamed Rice / Barley Rice", "Grilled Mackerel with Teriyaki Sauce", "Roasted Seaweed / Scorched Rice Tea"],
     ["Grilled Mackerel with Teriyaki Sauce"]),
    (["Shrimp Tempura Salad"], ["Shrimp Tempura Salad"]),
    (["Rice", "Kimchi fried rice", "mushroom soup", "pickled onions"], ["Kimchi fried rice", "mushroom soup"])
  ])
  func leadsWithWhatACourseIsChosenFor(_ dishes: [String], _ headline: [String]) {
    let course = CourseDishes(CafeteriaCourse(id: "c", name: nil, dishes: dishes, price: nil))

    #expect(course.headline == headline)
    #expect(course.headline.count + course.rest.count == dishes.count)
  }

  @Test func startsTheWeekWithTheDayOnCampus() throws {
    // Already Friday the 1st on campus.
    let week = CafeteriaDay.week(from: try Date("2026-12-31T16:00:00Z", strategy: .iso8601))

    #expect(week.count == 7)
    #expect(week.first == (try Date("2026-12-31T15:00:00Z", strategy: .iso8601)))
    #expect(week.map { Calendar.kaist.component(.day, from: $0) } == Array(1...7))
  }

  @Test func knowsADayWithNothingToEat() {
    func day(_ menu: CafeteriaDay.Menu) -> CafeteriaDay { CafeteriaDay(date: .now, menu: menu) }
    func menu(_ courses: [CafeteriaCourse]) -> CafeteriaMenu {
      CafeteriaMenu(placeID: "west", date: .now, meals: [
        CafeteriaMeal(kind: .lunch, serving: nil, courses: courses, notes: ["Closed"])
      ])
    }

    #expect(day(.loaded(nil)).isEmpty)
    #expect(day(.loaded(menu([]))).isEmpty)
    #expect(!day(.loaded(menu([CafeteriaCourse(id: "c", name: nil, dishes: ["Rice"], price: nil)]))).isEmpty)
    // Not known yet, so not to be shown as closed.
    #expect(!day(.loading).isEmpty)
    #expect(!day(.failed).isEmpty)
  }
}
