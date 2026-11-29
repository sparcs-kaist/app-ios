import Foundation
import Testing
import Moya
import BuddyDomain
@testable import BuddyDataCore

@Suite("Campus places")
struct CampusPlaceRepositoryTests {
  private let listJSON = #"""
  [
    {"id":"0193a0a0-0000-7000-8000-000000000001","building_id":null,"code":"N11","name_en":"Cafeteria","name_ko":"카이마루","type":"PLACE","category":"CAFETERIA","latitude":36.3737,"longitude":127.3593,"priority":1,"is_visible":true,"time_info":{"opens_at":"08:00:00","closes_at":"02:00:00"},"created_at":"2026-05-13T00:00:00.000Z","updated_at":"2026-05-13T00:00:00.000Z"},
    {"id":"0193a0a0-0000-7000-8000-000000000002","building_id":"0193a0a0-0000-7000-8000-000000000001","code":null,"name_en":"KAIST Post Office","name_ko":"우편취급국","type":"SERVICE","category":"OTHER","latitude":36.3739,"longitude":127.3597,"priority":2,"is_visible":true,"time_info":null,"created_at":"2026-05-13T00:00:00.000Z","updated_at":"2026-05-13T00:00:00.000Z"},
    {"id":"0193a0a0-0000-7000-8000-000000000003","building_id":null,"code":"O3","name_en":"Creative Learning Building Stop","name_ko":"창의학습관 정류장","type":"BUS_STOP","category":"OLEV","latitude":36.3707,"longitude":127.3627,"priority":3,"is_visible":true,"time_info":null,"created_at":"2026-05-13T00:00:00.000Z","updated_at":"2026-05-13T00:00:00.000Z"},
    {"id":"0193a0a0-0000-7000-8000-000000000004","building_id":null,"code":"X1","name_en":"Nowhere","name_ko":null,"type":"PLACE","category":"BUILDING","latitude":null,"longitude":null,"priority":0,"is_visible":true,"time_info":null,"created_at":"2026-05-13T00:00:00.000Z","updated_at":"2026-05-13T00:00:00.000Z"}
  ]
  """#

  private let detailJSON = #"""
  {"id":"0193a0a0-0000-7000-8000-000000000001","building_id":null,"code":"N11","name_en":"Cafeteria","name_ko":"카이마루","type":"PLACE","category":"CAFETERIA","keywords":"카이마루, 북측식당 ,Kaimaru","latitude":36.3737,"longitude":127.3593,"priority":1,"is_visible":true,"notes":{"summary":"Food court","floor":"1F","phone_number":42},"time_info":null,"created_at":"2026-05-13T00:00:00.000Z","updated_at":"2026-05-13T00:00:00.000Z","facilities":[]}
  """#

  @Test func mapsTheLocationList() async throws {
    let places = try await makeRepository(json: listJSON).fetchPlaces()
    #expect(places.map(\.id) == ["N11", "0193a0a0-0000-7000-8000-000000000002", "OV3"])

    let cafeteria = try #require(places.first)
    #expect(cafeteria.category == .cafeteria)
    #expect(cafeteria.priority == 1)
    #expect(cafeteria.locationID == "0193a0a0-0000-7000-8000-000000000001")
    #expect(cafeteria.openingHours?.intervals(on: 2) == [.init(opens: 0, closes: 120), .init(opens: 480, closes: 1440)])

    let postOffice = places[1]
    #expect(postOffice.category == .postOffice)
    #expect(postOffice.buildingCode == "N11")
    #expect(postOffice.code == nil)

    #expect(places[2].category == .olevStop)
    #expect(places[2].code == "OV3")
  }

  @Test func mergesDetailsIntoAListedPlace() async throws {
    let listed = try #require(try await makeRepository(json: listJSON).fetchPlaces().first)
    let detailed = try await makeRepository(json: detailJSON).fetchDetails(of: listed)
    #expect(detailed.keywords == ["카이마루", "북측식당", "Kaimaru"])
    #expect(detailed.summary == "Food court")
    #expect(detailed.floor == "1F")
    // A note of the wrong type is dropped, not fatal.
    #expect(detailed.phoneNumber == nil)
    // The detail had no hours, so the list's are kept.
    #expect(detailed.openingHours == listed.openingHours)
  }

  @Test func readsOpeningTimes() {
    #expect(CampusLocationTimeInfoDTO.minutes("09:30:00") == 570)
    #expect(CampusLocationTimeInfoDTO.minutes("24:00") == nil)
    let untilMidnight = CampusLocationTimeInfoDTO(opensAt: "09:00", closesAt: "00:00").toModel()
    #expect(untilMidnight?.intervals(on: 1) == [.init(opens: 540, closes: 1440)])
    #expect(CampusLocationTimeInfoDTO(opensAt: "00:00", closesAt: "00:00").toModel()?.isAlwaysOpen == true)
    #expect(CampusLocationTimeInfoDTO(opensAt: nil, closesAt: "18:00").toModel() == nil)
  }

  @Test func keepsTheLastListForTheNextLaunch() async throws {
    let cacheURL = FileManager.default.temporaryDirectory.appendingPathComponent("campus-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: cacheURL) }

    #expect(await makeRepository(json: listJSON, cacheURL: cacheURL).cachedPlaces() == nil)
    let fetched = try await makeRepository(json: listJSON, cacheURL: cacheURL).fetchPlaces()

    // A later launch with the server down still has the places from last time.
    let offline = makeRepository(json: "", status: 503, cacheURL: cacheURL)
    await #expect(throws: (any Error).self) { _ = try await offline.fetchPlaces() }
    #expect(await offline.cachedPlaces() == fetched)
  }

  private func makeRepository(json: String, status: Int = 200, cacheURL: URL? = nil) -> CampusPlaceRepository {
    let data = Data(json.utf8)
    let provider = MoyaProvider<CampusLocationTarget>(endpointClosure: { target in
      Endpoint(url: URL(target: target).absoluteString,
               sampleResponseClosure: { .networkResponse(status, data) },
               method: target.method, task: target.task, httpHeaderFields: target.headers)
    }, stubClosure: MoyaProvider.immediatelyStub)
    return CampusPlaceRepository(provider: provider, cacheURL: cacheURL)
  }
}
