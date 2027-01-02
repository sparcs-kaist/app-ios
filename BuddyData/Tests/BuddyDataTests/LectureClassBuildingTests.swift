import Testing
import BuddyDomain

/// The buildings are as OTL has sent them over the years.
@Suite("Lecture class building")
struct LectureClassBuildingTests {
  private func lectureClass(_ code: String, _ name: String) -> LectureClass {
    LectureClass(day: .mon, begin: 540, end: 630, buildingCode: code, buildingName: name, roomName: "101")
  }

  @Test(arguments: [
    ("E11", "(E11)창의학습관", "E11"),
    ("304", "(E11)창의학습관", "E11"),
    ("610", "(W1-2)건설및환경공학과", "W1-2"),
    ("E3-1", "Computing Building", "E3-1")
  ])
  func findsTheCampusCode(code: String, name: String, expected: String) {
    #expect(lectureClass(code, name).campusCode == expected)
  }

  @Test(arguments: [("", "()"), ("0", "(0)서울캠퍼스기타(기타)"), ("200", "없음"), ("501", "(501)본원캠퍼스기타(기타)")])
  func hasNoCampusCodeOffTheMap(code: String, name: String) {
    #expect(lectureClass(code, name).campusCode == nil)
  }

  @Test func findsTheBuildingAmongPlaces() {
    func place(_ id: String, _ code: String?, _ category: CampusPlaceCategory) -> CampusPlace {
      CampusPlace(id: id, code: code, name: id, nameKo: id, category: category, latitude: 0, longitude: 0)
    }
    let places = [
      place("cafe", nil, .cafe), place("stop", "O1", .olevStop),
      place("E3", "E3", .building), place("E3-1", "E3-1", .academicBuilding)
    ]

    #expect(lectureClass("E3-1", "(E3-1)정보전자공학동").building(in: places)?.id == "E3-1")
    #expect(lectureClass("203", "(E3)정보전자공학동").building(in: places)?.id == "E3")
    #expect(lectureClass("E11", "(E11)창의학습관").building(in: places) == nil)
    #expect(lectureClass("O1", "").building(in: places) == nil)
  }
}
