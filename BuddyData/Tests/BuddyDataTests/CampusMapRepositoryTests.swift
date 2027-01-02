import CryptoKit
import Foundation
import Moya
import os
import Testing
import BuddyDomain
@testable import BuddyDataCore

@Suite("Campus map")
struct CampusMapRepositoryTests {
  // MARK: - Release

  @Test func downloadsTheTilesOnceAndKeepsThem() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])

    async let first = stub.repository.fetchTiles()
    async let second = stub.repository.fetchTiles()
    let tiles = try await [first, second]
    let later = try await stub.makeRepository().fetchTiles()

    #expect(tiles[0] == tiles[1])
    #expect(tiles[0] == later)
    #expect(try String(contentsOf: later.fileURL, encoding: .utf8) == "tiles")
    #expect(later.bounds == CampusMapTiles.Bounds(west: 127.3, south: 36.3, east: 127.4, north: 36.4))
    #expect(stub.downloadCount == 1)
  }

  @Test func usesTheSavedReleaseOffline() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    let online = try await stub.repository.fetchTiles()

    stub.respond { _ in (503, "") }

    #expect(try await stub.makeRepository().fetchTiles() == online)
  }

  @Test func staysOnTheSavedReleaseUntilTheNewTilesArrive() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    let old = try await stub.repository.fetchTiles()

    // What downloads for the new release isn't what its manifest promises.
    let next = MapAPIStub.manifest(files: ["campus.pmtiles": "new tiles"])
    stub.respond { _ in (200, next) }

    #expect(try await stub.makeRepository().fetchTiles() == old)
    stub.respond { _ in (503, "") }
    #expect(try await stub.makeRepository().fetchTiles() == old)
  }

  @Test func removesPastReleasesOnceNothingMayBeReadingThem() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    let old = try await stub.repository.fetchTiles()
    let next = MapAPIStub.manifest(files: ["campus.pmtiles": "new tiles"])
    stub.respond { _ in (200, next) }
    stub.serve(["campus.pmtiles": "new tiles"])

    // The map on screen still has the old file open.
    let new = try await stub.repository.fetchTiles()
    #expect(new != old)
    #expect(FileManager.default.fileExists(atPath: old.fileURL.path))

    #expect(try await stub.makeRepository().fetchTiles() == new)
    #expect(!FileManager.default.fileExists(atPath: old.fileURL.path))
    #expect(FileManager.default.fileExists(atPath: new.fileURL.path))
  }

  @Test func failsWithoutAReleaseOrASavedOne() async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (404, "") }

    await #expect(throws: (any Error).self) { try await stub.repository.fetchTiles() }
  }

  @Test func refusesTilesThatDontMatchTheirHash() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"], served: "half the til")

    await #expect(throws: CampusMapRepositoryError.self) { try await stub.repository.fetchTiles() }
  }

  // MARK: - Directions

  private static let road = #"{"nodes":[127.36,36.37,127.361,36.37],"snap":[3,3],"edges":[0,1,900,7,30]}"#

  @Test func findsWalksOnTheReleasesRoadsAndKeepsThemOffline() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles", "routing/graph.json": Self.road])
    let start = CampusRoute.Point(latitude: 36.37, longitude: 127.36)
    let end = CampusRoute.Point(latitude: 36.37, longitude: 127.361)
    _ = try await stub.repository.fetchTiles()

    async let there = stub.repository.fetchWalks(from: start, to: [end])
    async let back = stub.repository.fetchWalks(from: end, to: [start])
    let walks = try await [there, back]

    #expect(walks.map { $0.map { $0?.path } } == [[[start, end]], [[end, start]]])
    // The tiles, and the roads once.
    #expect(stub.downloadCount == 2)

    stub.respond { _ in (503, "") }
    #expect(try await stub.makeRepository().fetchWalks(from: start, to: [end]) == walks[0])
  }

  @Test func walksOnTheSavedRoadsWithoutAskingTheServer() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles", "routing/graph.json": Self.road])
    let start = CampusRoute.Point(latitude: 36.37, longitude: 127.36)
    let end = CampusRoute.Point(latitude: 36.37, longitude: 127.361)
    _ = try await stub.repository.fetchTiles()
    let walks = try await stub.repository.fetchWalks(from: start, to: [end])
    let requests = stub.paths.count

    let relaunched = stub.makeRepository()
    #expect(try await relaunched.fetchWalks(from: start, to: [end]) == walks)
    #expect(stub.paths.count == requests)

    // A release with other roads replaces them, once its map is here.
    let road = Self.road.replacingOccurrences(of: "127.361", with: "127.362")
    let files = ["campus.pmtiles": "new tiles", "routing/graph.json": road]
    let next = MapAPIStub.manifest(files: files)
    stub.respond { _ in (200, next) }
    stub.serve(files)
    _ = try await relaunched.fetchTiles()
    let far = CampusRoute.Point(latitude: 36.37, longitude: 127.362)
    #expect(try await relaunched.fetchWalks(from: start, to: [far]).first??.path == [start, far])
  }

  @Test func asksForTheRoadsAgainAfterFailing() async throws {
    let stub = try MapAPIStub(files: ["routing/graph.json": Self.road], served: "half")
    let point = CampusRoute.Point(latitude: 36.37, longitude: 127.36)
    await #expect(throws: CampusMapRepositoryError.self) { try await stub.repository.fetchWalks(from: point, to: [point]) }

    stub.serve(["routing/graph.json": Self.road])

    #expect(try await stub.repository.fetchWalks(from: point, to: [point]).first??.distance == 0)
  }

  // MARK: - Landmarks

  private static let landmarks = """
    [{"id":"E14","lat":36.37,"lon":127.36,"bearing":327.9,"scale":1.0,"packed":"landmarks/e14.lmk",
      "rich":{"bounds":[[-1,1],[0,2],[-3,3]],"floorSize":4,"floorLevels":[0,3.5],"day":"landmarks/e14-day.png",
              "night":"landmarks/e14-night.png","windows":"landmarks/e14.deflate","floors":"landmarks/e14.r8z"}},
     {"id":"GATE","lat":36.36,"lon":127.36,"bearing":0,"scale":1.0,"packed":"landmarks/gate.lmk"},
     {"id":"OLD","lat":36.36,"lon":127.36,"bearing":0,"scale":1.0,"model":"landmarks/old.usdz"}]
    """
  private static let landmarkFiles = [
    "landmarks/landmarks.json": landmarks, "landmarks/e14.lmk": "e14", "landmarks/gate.lmk": "gate",
    "landmarks/e14-day.png": "day", "landmarks/e14-night.png": "night", "landmarks/e14.deflate": "windows",
    "landmarks/e14.r8z": "floors", "landmarks/finishes/brick.png": "brick", "landmarks/finishes/brick-finish.png": "finish"
  ]

  private func text(_ url: URL?) throws -> String? {
    try url.map { try String(contentsOf: $0, encoding: .utf8) }
  }

  @Test func downloadsTheLandmarksOnceAndKeepsThemOffline() async throws {
    let stub = try MapAPIStub(files: Self.landmarkFiles.merging(["campus.pmtiles": "tiles"]) { $1 })
    _ = try await stub.repository.fetchTiles()

    let plain = try await stub.repository.fetchLandmarks(withLight: false)

    // The last one has no packed model to draw.
    #expect(plain.map(\.id) == ["E14", "GATE"])
    #expect(plain.first?.bearing == 327.9)
    #expect(try plain.map { try text($0.modelURL) } == ["e14", "gate"])
    #expect(plain.first?.materials.isEmpty == true)
    #expect(stub.downloadCount == 4)

    let lit = try await stub.repository.fetchLandmarks(withLight: true)

    let light = try #require(lit.first?.light)
    #expect(light.bounds == [-1...1, 0...2, -3...3])
    #expect(try [light.day, light.night, light.windows, light.floors?.url].map(text) == ["day", "night", "windows", "floors"])
    #expect(light.floors?.size == 4 && light.floors?.levels == [0, 3.5])
    #expect(lit.last?.light == nil)
    #expect(try lit.last?.materials.mapValues { try text($0) } == ["brick": "brick", "brick-finish": "finish"])
    #expect(stub.downloadCount == 10)

    stub.respond { _ in (503, "") }
    #expect(try await stub.makeRepository().fetchLandmarks(withLight: true) == lit)
    #expect(stub.downloadCount == 10)
  }

  @Test func aLandmarkThatCantBeDownloadedLeavesTheOthers() async throws {
    let stub = try MapAPIStub(files: Self.landmarkFiles)
    stub.serve(Self.landmarkFiles.filter { $0.key != "landmarks/e14.lmk" })

    #expect(try await stub.repository.fetchLandmarks(withLight: true).map(\.id) == ["GATE"])
  }

  @Test func aLandmarkIsShownWithoutTheLightThatCantBeDownloaded() async throws {
    let stub = try MapAPIStub(files: Self.landmarkFiles)
    stub.serve(Self.landmarkFiles.filter { !["landmarks/e14-day.png", "landmarks/e14.r8z", "landmarks/finishes/brick.png"].contains($0.key) })

    let landmarks = try await stub.repository.fetchLandmarks(withLight: true)

    #expect(landmarks.map(\.id) == ["E14", "GATE"])
    let light = try #require(landmarks.first?.light)
    #expect(light.day == nil && light.floors == nil)
    #expect(try text(light.night) == "night")
    #expect(landmarks.first?.materials.keys.sorted() == ["brick-finish"])
  }

  @Test func opensTheSavedLandmarksWithoutAskingTheServer() async throws {
    let stub = try MapAPIStub(files: Self.landmarkFiles.merging(["campus.pmtiles": "tiles"]) { $1 })
    #expect(await stub.repository.savedLandmarks().isEmpty)
    _ = try await stub.repository.fetchTiles()
    _ = try await stub.repository.fetchLandmarks(withLight: false)

    // Left before their light arrived: still worth showing.
    let plain = await stub.makeRepository().savedLandmarks()
    #expect(plain.map(\.id) == ["E14", "GATE"])
    #expect(plain.first?.light?.day == nil)

    let lit = try await stub.repository.fetchLandmarks(withLight: true)
    let (requests, downloads) = (stub.paths.count, stub.downloadCount)

    #expect(await stub.makeRepository().savedLandmarks() == lit)
    #expect(stub.paths.count == requests)
    #expect(stub.downloadCount == downloads)

    // The system may clear the cache; what is left still shows.
    try FileManager.default.removeItem(at: #require(lit.first?.modelURL))
    #expect(await stub.makeRepository().savedLandmarks().map(\.id) == ["GATE"])
  }

  @Test func asksForTheReleaseOnceForTheMapAndItsLandmarks() async throws {
    let stub = try MapAPIStub(files: Self.landmarkFiles.merging(["campus.pmtiles": "tiles"]) { $1 })
    _ = try await stub.repository.fetchTiles()

    _ = try await stub.repository.fetchLandmarks(withLight: false)
    _ = try await stub.repository.fetchLandmarks(withLight: true)
    #expect(stub.paths == ["/map/manifest"])

    // The map itself always asks: there may be a new one.
    _ = try await stub.repository.fetchTiles()
    #expect(stub.paths.count == 2)
  }

  @Test func aReleaseWithoutLandmarksHasNone() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    #expect(try await stub.repository.fetchLandmarks(withLight: true).isEmpty)
  }

  // MARK: - Places

  @Test func readsPlaces() async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (200, #"""
      {"type":"FeatureCollection","features":[
        {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3593,36.3737]},"properties":
          {"id":"a","building_id":null,"code":"N11","name_ko":"카이마루","name_en":"Kaimaru","subtitle_ko":"학생 식당","subtitle_en":"Student Cafeteria","type":"BUILDING","category":"CAFETERIA","priority":1,"cafeteria_id":"kaimaru","keywords":"카마, 학식, ","rating_distribution":[1,0,0,2,1]}},
        {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3594,36.3738]},"properties":
          {"id":"b","building_id":"a","code":null,"name_ko":"우체국","name_en":null,"type":"FACILITY","category":"SOMETHING_NEW","priority":3,"cafeteria_id":null}}
      ]}
      """#) }

    let places = try await stub.repository.fetchPlaces()

    #expect(places.map(\.id) == ["a", "b"])
    #expect(places[0].category == .cafeteria)
    #expect(places[0].cafeteriaID == "kaimaru")
    #expect(places[0].keywords == ["카마", "학식"])
    #expect(places[1].keywords.isEmpty)
    #expect(places[0].ratingDistribution == [1, 0, 0, 2, 1])
    #expect(places[1].ratingDistribution == nil)
    #expect(places[0].customSubtitleKo == "학생 식당")
    #expect(places[0].customSubtitle == "Student Cafeteria")
    #expect(places[0].adding(CampusPlaceDetails()).customSubtitleKo == "학생 식당")
    #expect(places[1].customSubtitle == nil)
    #expect(places[0].latitude == 36.3737)
    #expect(places[1].name == "우체국")
    #expect(places[1].category == .other)
    #expect(places[1].buildingID == "a")
    #expect(places[1].buildingCode == "N11")
    #expect(places[1].priority == 3)
  }

  @Test(arguments: [
    ("POST_OFFICE", CampusPlaceCategory.postOffice), ("CLINIC", .clinic), ("PHARMACY", .pharmacy),
    ("SMOKING_AREA", .smokingArea)
  ])
  func readsTheCategory(_ name: String, _ category: CampusPlaceCategory) async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (200, #"""
      {"type":"FeatureCollection","features":[
        {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3593,36.3737]},"properties":
          {"id":"a","name_ko":"장소","category":"\#(name)","priority":3}}
      ]}
      """#) }

    #expect(try await stub.repository.fetchPlaces().first?.category == category)
  }

  /// One without a position, one without an ID, one that is no place at all.
  @Test func skipsOnlyThePlacesItCantRead() async throws {
    let stub = try MapAPIStub(files: [:])
    let bad = #"""
      {"type":"Feature","geometry":null,"properties":{"id":"x","name_ko":"가","category":"CAFE","priority":3}},
      {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3593,36.3737]},"properties":{"name_ko":"나","category":"CAFE","priority":3}},
      null
      """#
    stub.respond { _ in (200, #"""
      {"type":"FeatureCollection","features":[\#(bad),
        {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3593,36.3737]},"properties":
          {"id":"a","name_ko":"장소","category":"CAFE","priority":3}}
      ]}
      """#) }
    #expect(try await stub.repository.fetchPlaces().map(\.id) == ["a"])

    // Nothing but those is no campus: the places seen last are better.
    stub.respond { _ in (200, #"{"type":"FeatureCollection","features":[\#(bad)]}"#) }
    #expect(try await stub.repository.fetchPlaces().map(\.id) == ["a"])
  }

  @Test func usesTheSavedPlacesOffline() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    let manifest = stub.manifest
    stub.respond { target in
      target.path == "/map/manifest" ? (200, manifest) : (200, #"""
        {"type":"FeatureCollection","features":[
          {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3593,36.3737]},"properties":
            {"id":"a","building_id":null,"code":"N11","name_ko":"카이마루","name_en":"Kaimaru","type":"BUILDING","category":"CAFETERIA","priority":1,"cafeteria_id":"kaimaru"}}
        ]}
        """#)
    }
    let online = try await stub.repository.fetchPlaces()
    // Cleaning up past releases leaves them alone.
    _ = try await stub.repository.fetchTiles()

    stub.respond { _ in (503, "") }

    #expect(try await stub.makeRepository().fetchPlaces() == online)
  }

  // MARK: - Saved map

  @Test func opensTheSavedMapWithoutAskingTheServer() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    let manifest = stub.manifest
    stub.respond { target in
      target.path == "/map/manifest" ? (200, manifest) : (200, #"""
        {"type":"FeatureCollection","features":[
          {"type":"Feature","geometry":{"type":"Point","coordinates":[127.3593,36.3737]},"properties":
            {"id":"a","building_id":null,"code":"N11","name_ko":"카이마루","name_en":"Kaimaru","type":"BUILDING","category":"CAFETERIA","priority":1,"cafeteria_id":"kaimaru"}}
        ]}
        """#)
    }
    #expect(await stub.repository.savedMap()?.tiles == nil)
    let tiles = try await stub.repository.fetchTiles()
    // Tiles without places aren't a map yet.
    #expect(await stub.makeRepository().savedMap()?.tiles == nil)
    let places = try await stub.repository.fetchPlaces()
    let requests = stub.paths.count

    let saved = try #require(await stub.makeRepository().savedMap())

    #expect(saved.tiles == tiles)
    #expect(saved.places == places)
    #expect(stub.paths.count == requests)
    #expect(stub.downloadCount == 1)

    // The system may clear the cache; the map is then fetched, not shown broken.
    try FileManager.default.removeItem(at: tiles.fileURL)
    #expect(await stub.makeRepository().savedMap()?.tiles == nil)
  }

  @Test func keepsTheSavedMapsTilesWhileANewReleaseReplacesThem() async throws {
    let stub = try MapAPIStub(files: ["campus.pmtiles": "tiles"])
    let manifest = stub.manifest
    stub.respond { target in
      target.path == "/map/manifest" ? (200, manifest) : (200, #"{"type":"FeatureCollection","features":[]}"#)
    }
    _ = try await stub.repository.fetchTiles()
    _ = try await stub.repository.fetchPlaces()

    let relaunched = stub.makeRepository()
    let saved = try #require(await relaunched.savedMap())
    let next = MapAPIStub.manifest(files: ["campus.pmtiles": "new tiles"])
    stub.respond { _ in (200, next) }
    stub.serve(["campus.pmtiles": "new tiles"])

    #expect(try await relaunched.fetchTiles() != saved.tiles)
    #expect(FileManager.default.fileExists(atPath: saved.tiles.fileURL.path))
  }

  @Test func readsPlaceDetails() async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (200, #"""
      {"id":"a","keywords":"coffee, 커피,","hours":{"weekly":{"mon":[["17:00","24:00"],["09:00","14:30"]],"sun":[]},"note":null},
       "menu":[{"name_ko":"라떼","name_en":"Latte","price":3000},{"name_ko":"차","name_en":null,"price":2000}]}
      """#) }

    let details = try await stub.repository.fetchPlaceDetails(id: "a")

    #expect(stub.paths == ["/locations/a"])
    #expect(details.keywords == ["coffee", "커피"])
    #expect(details.openingHours?.weekly[2] == [.init(opens: 540, closes: 870), .init(opens: 1020, closes: 1440)])
    #expect(details.openingHours?.weekly[1] == [])
    #expect(details.menu?.sections.flatMap(\.items).map(\.price) == [3000, 2000])
  }

  @Test func readsPhoneAndWebsite() async throws {
    let stub = try MapAPIStub(files: [:])
    func details(_ notes: String) async throws -> CampusPlaceDetails {
      stub.respond { _ in (200, #"{"id":"a","keywords":null,"hours":null,"menu":null,"notes":\#(notes)}"#) }
      return try await stub.repository.fetchPlaceDetails(id: "a")
    }

    let both = try await details(#"{"phone":"042-350-2221","website":"https://library.kaist.ac.kr/","description":{"ko":"책"}}"#)
    #expect(both.phoneNumber == "042-350-2221")
    #expect(both.website?.absoluteString == "https://library.kaist.ac.kr/")

    let none = try await details("null")
    #expect(none.phoneNumber == nil && none.website == nil)
    #expect(try await details(#"{"website":"tel:0423502221"}"#).website == nil)

    let place = CampusPlace(id: "a", name: "A", nameKo: "가", category: .library, latitude: 0, longitude: 0)
    #expect(place.adding(both).phoneNumber == "042-350-2221" && place.adding(both).website == both.website)
  }

  @Test func opensTheWebsiteInTheUsersLanguage() async throws {
    let stub = try MapAPIStub(files: [:])
    func website(_ notes: String) async throws -> String? {
      stub.respond { _ in (200, #"{"id":"a","keywords":null,"hours":null,"menu":null,"notes":\#(notes)}"#) }
      return try await stub.repository.fetchPlaceDetails(id: "a").website?.absoluteString
    }
    let isKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? false

    let both = try await website(#"{"website":"https://a.kr/kr","website_en":"https://a.kr/en"}"#)
    #expect(both == (isKorean ? "https://a.kr/kr" : "https://a.kr/en"))
    // One link serves both languages.
    #expect(try await website(#"{"website":"https://a.kr/kr","website_en":null}"#) == "https://a.kr/kr")
    #expect(try await website(#"{"website":"https://a.kr/kr","website_en":"tel:0423502221"}"#) == "https://a.kr/kr")
  }

  @Test func asksForMenusInTheAppsLanguage() {
    #expect(CampusMapTarget.cafeteriaMenus(date: .now).headers?["Accept-Language"] == Bundle.main.preferredLocalizations.first)
  }

  @Test func readsTheDescription() async throws {
    let stub = try MapAPIStub(files: [:])
    func summary(_ description: String) async throws -> String? {
      stub.respond { _ in (200, #"{"id":"a","keywords":null,"hours":null,"menu":null,"notes":{"phone":"1","description":\#(description)}}"#) }
      let details = try await stub.repository.fetchPlaceDetails(id: "a")
      // Whatever is in it, the rest of the notes are read.
      #expect(details.phoneNumber == "1")
      return details.summary
    }

    #expect(try await summary(#"{"ko":"책","en":null}"#) == "책")
    let either = try #require(try await summary(#"{"ko":"책","en":"Books"}"#))
    #expect(["책", "Books"].contains(either))
    #expect(try await summary(#"{"ko":" "}"#) == nil)
    #expect(try await summary("null") == nil)
    #expect(try await summary(#""Books""#) == nil)

    let place = CampusPlace(id: "a", name: "A", nameKo: "가", category: .library, latitude: 0, longitude: 0, summary: "Old")
    #expect(place.adding(CampusPlaceDetails(summary: "New")).summary == "New")
    #expect(place.adding(CampusPlaceDetails()).summary == "Old")
  }

  @Test func readsSpecialDays() async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (200, #"""
      {"id":"a","keywords":null,"menu":null,"hours":{"weekly":{"sat":[["09:00","18:00"]]},"note":null,"special_days":[
        {"date":"2027-02-06","ranges":[],"is_holiday":true,"name":{"ko":"설날 전날","en":"Lunar New Year's Eve"}},
        {"date":"2027-02-10","ranges":[["13:00","15:00"],["10:00","12:00"]],"is_holiday":false,"name":null}]}}
      """#) }

    let hours = try #require(await stub.repository.fetchPlaceDetails(id: "a").openingHours)

    let day = { Calendar.kaist.date(from: DateComponents(year: 2027, month: 2, day: $0, hour: 15))! }
    let holiday = try #require(hours.specialDay(on: day(6)))
    #expect(holiday.intervals.isEmpty && holiday.isHoliday && holiday.name?.isEmpty == false)
    #expect(hours.intervals(on: day(10)) == [.init(opens: 600, closes: 720), .init(opens: 780, closes: 900)])
    #expect(hours.specialDay(on: day(10))?.name == nil)
    #expect(hours.intervals(on: day(13)) == [.init(opens: 540, closes: 1080)])
    #expect(hours.special.count == 2)
  }

  @Test(arguments: ["{}", #"{"sun":[],"mon":[],"tue":[],"wed":[],"thu":[],"fri":[],"sat":[]}"#])
  func hoursWithOnlyANoteAreUnknownRatherThanClosed(weekly: String) async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (200, #"{"id":"a","keywords":null,"hours":{"weekly":\#(weekly),"note":{"ko":"문의","en":"Ask"}},"menu":null}"#) }

    let details = try await stub.repository.fetchPlaceDetails(id: "a")

    #expect(details.openingHours == nil)
    #expect(details.hoursNote != nil)
    #expect(details.menu == nil)
  }

  // MARK: - Shuttle

  @Test func readsTheLoopAndCutsItsLineAtTheStops() async throws {
    // Out along a road and back on it, so the second and third stops lie on points passed twice.
    let line = #"{"features":[{"geometry":{"coordinates":[[127.360,36.370],[127.361,36.370],[127.362,36.370],[127.363,36.370],[127.362,36.370],[127.361,36.370],[127.360,36.370]]},"properties":{"route_id":"r"}}]}"#
    let stub = try MapAPIStub(files: ["bus_routes.geojson": line])
    let manifest = stub.manifest
    stub.respond { target in
      target.path == "/bus/routes" ? (200, #"""
        [{"id":"r","kind":"OLEV","loop":true,
          "stops":[{"location_id":"s1","minutes":0},{"location_id":"s2","minutes":4},{"location_id":"s3","minutes":10},{"location_id":"s1","minutes":15}],
          "timetables":[{"name":"Weekday","days":["mon","tue"],"departures":["09:15","08:30"]}]}]
        """#) : (200, manifest)
    }
    let places = [("s1", 127.360), ("s2", 127.363), ("s3", 127.361)].map { id, longitude in
      CampusPlace(id: id, name: id, nameKo: id, category: .olevStop, latitude: 36.3701, longitude: longitude)
    }

    let timetable = try #require(try await stub.repository.fetchOLEVTimetable(places: places))

    #expect(timetable.stops.map(\.placeID) == ["s1", "s2", "s3"])
    #expect(timetable.loopDuration == 15)
    #expect(timetable.services == [.init(days: [2, 3], departures: [510, 555])])
    #expect(timetable.stops.map { $0.path.map(\.longitude) } == [
      [127.360, 127.361, 127.362, 127.363], [127.363, 127.362, 127.361], [127.361, 127.360]
    ])
  }

  /// The roads stay with their own stops when one of them isn't among the places.
  @Test(arguments: [
    (["s2", "s3"], [[], [127.363, 127.362, 127.361], []]),
    (["s1", "s3"], [[], [], [127.361, 127.360]]),
    (["s1", "s2"], [[127.360, 127.361, 127.362, 127.363], [], []])
  ] as [([String], [[Double]])])
  func aStopMissingFromThePlacesKeepsTheOtherRoads(known: [String], roads: [[Double]]) async throws {
    let line = #"{"features":[{"geometry":{"coordinates":[[127.360,36.370],[127.361,36.370],[127.362,36.370],[127.363,36.370],[127.362,36.370],[127.361,36.370],[127.360,36.370]]},"properties":{"route_id":"r"}}]}"#
    let stub = try MapAPIStub(files: ["bus_routes.geojson": line])
    let manifest = stub.manifest
    stub.respond { target in
      target.path == "/bus/routes" ? (200, #"""
        [{"id":"r","kind":"OLEV","loop":true,
          "stops":[{"location_id":"s1","minutes":0},{"location_id":"s2","minutes":4},{"location_id":"s3","minutes":10},{"location_id":"s1","minutes":15}],
          "timetables":[]}]
        """#) : (200, manifest)
    }
    let places = [("s1", 127.360), ("s2", 127.363), ("s3", 127.361)].filter { known.contains($0.0) }.map { id, longitude in
      CampusPlace(id: id, name: id, nameKo: id, category: .olevStop, latitude: 36.3701, longitude: longitude)
    }

    let timetable = try #require(try await stub.repository.fetchOLEVTimetable(places: places))

    #expect(timetable.stops.map(\.placeID) == ["s1", "s2", "s3"])
    #expect(timetable.stops.map { $0.path.map(\.longitude) } == roads)
  }

  @Test func theTimetableSurvivesAMissingLine() async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { target in
      target.path == "/bus/routes"
        ? (200, #"[{"id":"r","kind":"OLEV","loop":false,"stops":[{"location_id":"s1","minutes":0},{"location_id":"s2","minutes":4}],"timetables":[]}]"#)
        : (500, "")
    }

    let timetable = try #require(try await stub.repository.fetchOLEVTimetable(places: []))

    #expect(timetable.stops.map(\.offset) == [0, 4])
    #expect(timetable.loopDuration == nil)
  }

  /// On the way back to the first stop, the bus is still on the map.
  @Test func aLoopBusDrivesBackToTheFirstStop() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Seoul"))
    let timetable = OLEVTimetable(
      services: [.init(days: [4], departures: [600])],
      stops: [.init(placeID: "s1", offset: 0), .init(placeID: "s2", offset: 10)],
      loopDuration: 20
    )
    let wednesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 10, minute: 15)))

    let bus = try #require(timetable.buses(at: wednesday, calendar: calendar).first)

    #expect(bus.fromStopIndex == 1)
    #expect(bus.toStopIndex == 0)
    #expect(bus.fraction == 0.5)
    #expect(timetable.buses(at: wednesday.addingTimeInterval(86_400), calendar: calendar).isEmpty)
  }

  /// Without being told a calendar: the shuttle runs on campus time, wherever the phone is.
  @Test func listsTheFirstDayWithABusToCome() throws {
    let timetable = OLEVTimetable(
      services: [.init(days: [2, 3, 4, 5, 6], departures: [600, 660])], stops: [.init(placeID: "s", offset: 5)]
    )
    func departures(after date: String) throws -> [String] {
      timetable.departuresOfNextServiceDay(at: "s", after: try Date(date, strategy: .iso8601))
        .map { $0.formatted(.iso8601) }
    }
    let friday = ["2027-01-08T01:05:00Z", "2027-01-08T02:05:00Z"], monday = ["2027-01-11T01:05:00Z", "2027-01-11T02:05:00Z"]

    // Friday at 10:30 on campus, with one gone by.
    #expect(try departures(after: "2027-01-08T01:30:00Z") == friday)
    // Later that Friday, and early on Monday while it is still Sunday in London.
    #expect(try departures(after: "2027-01-08T09:00:00Z") == monday)
    #expect(try departures(after: "2027-01-10T16:00:00Z") == monday)
    let early = try Date("2027-01-10T16:00:00Z", strategy: .iso8601)
    #expect(timetable.arrivals(at: "s", around: early).next?.formatted(.iso8601) == monday[0])
    #expect(timetable.departuresOfNextServiceDay(at: "elsewhere", after: .now).isEmpty)
  }

  // MARK: - Menus

  @Test func readsTheMenusOfTheCafeteriasOnTheMap() async throws {
    let stub = try MapAPIStub(files: [:])
    stub.respond { _ in (200, #"""
      [{"cafeteria":{"id":"west","name":"West"},"date":"2026-12-30","meals":[
         {"type":"breakfast","starts_at":null,"ends_at":null,"menus":[],"notes":[]},
         {"type":"lunch","starts_at":"2026-12-30T11:20:00+09:00","ends_at":"2026-12-30T13:30:00+09:00","notes":["Closes early"],
          "menus":[{"name":null,"price":null,"price_estimated":false,"kcal":812,"sold_out":true,"items":["Rice","Soup"]}]}]},
       {"cafeteria":{"id":"elsewhere","name":"Elsewhere"},"date":"2026-12-30","meals":[]}]
      """#) }
    let west = CampusPlace(id: "p", name: "W2", nameKo: "W2", category: .cafeteria, latitude: 0, longitude: 0, cafeteriaID: "west")
    let other = CampusPlace(id: "q", name: "Q", nameKo: "Q", category: .cafe, latitude: 0, longitude: 0)

    // Still the 30th on campus, whatever the day is in London.
    let date = try Date("2026-12-29T15:30:00Z", strategy: .iso8601)
    let menus = try await stub.repository.fetchCafeteriaMenus(for: [west, other], on: date)

    let meal = try #require(menus.first?.meals.first)
    #expect(menus.map(\.placeID) == ["p"])
    #expect(menus[0].date == date)
    #expect(stub.queries.last == "date=2026-12-30")
    #expect(menus[0].meals.map(\.kind) == [.lunch])
    #expect(meal.serving == OpeningHours.Interval(opens: 680, closes: 810))
    #expect(meal.notes == ["Closes early"])
    #expect(meal.courses.first?.price == nil)
    #expect(meal.courses.first?.isSoldOut == true)
    #expect(meal.courses.first?.dishes == ["Rice", "Soup"])
  }
}

/// Answers the map's requests, and serves its release files from memory into a directory of its own.
private final class MapAPIStub: Sendable {
  typealias Response = @Sendable (CampusMapTarget) -> (Int, String)

  private struct State {
    var response: Response
    var paths: [String] = []
    var queries: [String] = []
    var downloads = 0
    var served: [String: String]
  }

  let manifest: String
  let repository: CampusMapRepository
  private let state: OSAllocatedUnfairLock<State>
  private let build: @Sendable () -> CampusMapRepository

  /// `served` replaces what a download really contains.
  init(files: [String: String], served: String? = nil) throws {
    let manifest = Self.manifest(files: files)
    let state = OSAllocatedUnfairLock(initialState: State(
      response: { _ in (200, manifest) },
      served: files.mapValues { served ?? $0 }
    ))
    let directory = URL.temporaryDirectory.appending(path: "CampusMapTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    let build: @Sendable () -> CampusMapRepository = {
      let provider = MoyaProvider<CampusMapTarget>(
        endpointClosure: { target in
          let (status, body) = state.withLock { state in
            state.paths.append(target.path)
            if case .requestParameters(let parameters, _) = target.task {
              state.queries.append(parameters.map { "\($0)=\($1)" }.joined(separator: "&"))
            }
            return state.response(target)
          }
          return Endpoint(
            url: URL(target: target).absoluteString,
            sampleResponseClosure: { .networkResponse(status, Data(body.utf8)) },
            method: target.method,
            task: target.task,
            httpHeaderFields: target.headers
          )
        },
        stubClosure: MoyaProvider.immediatelyStub
      )
      return CampusMapRepository(provider: provider, directory: directory) { url in
        let content = state.withLock { state in
          state.downloads += 1
          return state.served[String(url.path.dropFirst())] ?? ""
        }
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try Data(content.utf8).write(to: file)
        return file
      }
    }
    self.manifest = manifest
    self.state = state
    self.build = build
    repository = build()
  }

  /// Another launch of the app: the same files, nothing in memory.
  func makeRepository() -> CampusMapRepository { build() }

  static func manifest(files: [String: String]) -> String {
    let entries = files.map { name, content in
      let hash = SHA256.hash(data: Data(content.utf8)).map { String(format: "%02x", $0) }.joined()
      return #""\#(name)":{"url":"https://files.test/\#(name)","size":1,"sha256":"\#(hash)"}"#
    }
    return #"{"bounds":[127.3,36.3,127.4,36.4],"files":{\#(entries.joined(separator: ","))}}"#
  }

  func serve(_ files: [String: String]) {
    state.withLock { $0.served = files }
  }

  func respond(_ response: @escaping Response) {
    state.withLock { $0.response = response }
  }

  var paths: [String] { state.withLock { $0.paths } }
  var queries: [String] { state.withLock { $0.queries } }
  var downloadCount: Int { state.withLock { $0.downloads } }
}
