//
//  LectureSyllabusTests.swift
//  BuddyData
//

import Foundation
import Testing
import BuddyDomain

@Suite("Lecture syllabus link")
struct LectureSyllabusTests {
  @Test(arguments: [(SemesterType.spring, "1"), (.summer, "2"), (.autumn, "3"), (.winter, "4")])
  func findsTheLectureInItsSemester(semester: SemesterType, number: String) throws {
    let lecture = Lecture.mock
    let query = try query(of: lecture, semester: semester)
    #expect(query["syy"] == "2026")
    #expect(query["smtDivCd"] == number)
    #expect(query["subjtCd"] == lecture.code)
    // `"1"` would open whichever section comes first.
    #expect(query["syllabusOpenYn"] == "0")
  }

  @Test(arguments: [
    ("cs101.kaist.ac.kr", "https://cs101.kaist.ac.kr"),
    ("sglab.kaist.ac.kr/~sungeui/MPA/", "https://sglab.kaist.ac.kr/~sungeui/MPA/"),
    ("docs.google.com/document/d/1ig-_Y/edit?usp=sharing", "https://docs.google.com/document/d/1ig-_Y/edit?usp=sharing"),
    ("https://plrg.kaist.ac.kr/lectures", "https://plrg.kaist.ac.kr/lectures"),
    ("http://old.kaist.ac.kr", "http://old.kaist.ac.kr"),
    ("KLMS (https://klms.kaist.ac.kr)", "https://klms.kaist.ac.kr")
  ])
  func readsTheWebsite(text: String, website: String) {
    #expect(Lecture.syllabusWebsite(in: text)?.absoluteString == website)
  }

  @Test(arguments: ["", " ", "KLMS", "없음", "N/A", "professor@kaist.ac.kr"])
  func ignoresWhatIsNotAWebsite(text: String) {
    #expect(Lecture.syllabusWebsite(in: text) == nil)
  }

  private func query(of lecture: Lecture, semester: SemesterType) throws -> [String: String] {
    let url = try #require(lecture.syllabusURL(year: 2026, semester: semester))
    #expect(url.host() == "erp.kaist.ac.kr")

    let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
    #expect(items.first { $0.name == "link" }?.value == "estblSubjt")
    let params = try #require(items.first { $0.name == "params" }?.value)
    let data = try #require(Data(base64Encoded: params))
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: String])
  }
}
