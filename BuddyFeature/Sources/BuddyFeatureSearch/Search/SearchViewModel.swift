//
//  SearchViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 26/09/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import BuddyFeatureShared
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "SearchViewModel")

@MainActor
@Observable
class SearchViewModel {
  // MARK: - Properties
  enum ViewState: Equatable {
    case loading
    case loaded
    case error(message: String)
  }
  var courses: [CourseSummary] = []
  var posts: [AraPost] = []

  /// Greys the post out in the results as soon as it is opened.
  func markRead(postID: Int) {
    posts.markRead(postID: postID)
  }
  var taxiRooms: [TaxiRoom] = []

  var state: ViewState = .loaded
  /// Why each section that couldn't be fetched wasn't. One server being down takes away only its
  /// own section, so `state` is an error only when nothing in the chosen scope arrived.
  private(set) var sectionErrors: [SearchScope: String] = [:]

  // Infinite Scroll Properties
  var isLoadingMore: Bool = false
  var hasMorePages: Bool = true
  var currentPage: Int = 1
  var totalPages: Int = 0
  var pageSize: Int = 30
  private(set) var hasMoreCourses: Bool = false
  @ObservationIgnored private var isLoadingMoreCourses: Bool = false
  @ObservationIgnored private var courseOffset: Int = 0
  private static let coursePageSize = 150

  // Search Properties
  var searchText: String = "" {
    didSet { scheduleSearch() }
  }
  var searchScope: SearchScope = .all {
    didSet {
      if searchScope != oldValue { scopeDidChange() }
    }
  }

  // Course Filter Properties
  var courseFilter = LectureSearchFilter() {
    didSet { scheduleSearch() }
  }
  var coursePeriod: CourseSearchPeriod? {
    didSet { scheduleSearch() }
  }
  private(set) var departments: [DepartmentOption] = []
  /// The user's interested departments from Settings, listed first in the department picker.
  private(set) var interestedDepartmentIDs: Set<Int> = []
  private(set) var departmentState: DepartmentOptionsViewState = .loading

  /// Whether there is anything to search for: a keyword, or course filters in the Courses scope.
  var hasCriteria: Bool { !courseQuery.isEmpty }

  /// Departments chosen in the course filter, in the order the server lists them.
  var selectedDepartments: [DepartmentOption] {
    departments.filter { courseFilter.departmentIDs.contains($0.id) }
  }

  private struct CourseQuery: Equatable {
    var keyword: String = ""
    var filter = LectureSearchFilter()
    var period: CourseSearchPeriod?

    var isEmpty: Bool { keyword.isEmpty && filter.isEmpty && period == nil }
  }

  @ObservationIgnored private var searchTask: Task<Void, Never>?
  @ObservationIgnored private var lastKeyword: String = ""
  @ObservationIgnored private var lastCourseQuery = CourseQuery()
  /// Set when the keyword changes, because posts and rides then need fetching again too.
  /// A filter change on its own only refetches courses.
  @ObservationIgnored private var needsFullFetch: Bool = false
  /// Set when `courses` no longer match `lastCourseQuery`. The Posts and Rides scopes don't list
  /// courses, so there this stays set until a scope that does is chosen.
  @ObservationIgnored private var needsCourseFetch: Bool = false
  /// Bumped for every new fetch so a slow response cannot overwrite a newer one.
  @ObservationIgnored private var fetchGeneration = 0

  /// Courses are only listed in the All and Courses scopes.
  private var showsCourses: Bool {
    searchScope == .all || searchScope == .courses
  }

  private var shownSections: [SearchScope] {
    searchScope == .all ? [.courses, .posts, .taxi] : [searchScope]
  }

  private var keyword: String {
    searchText.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  // The filters belong to the Courses scope, the only place their chips are shown; the course
  // preview in the All scope stays a plain keyword search.
  private var courseQuery: CourseQuery {
    searchScope == .courses
      ? CourseQuery(keyword: keyword, filter: courseFilter, period: coursePeriod)
      : CourseQuery(keyword: keyword)
  }

  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.araBoardUseCase) private var araBoardUseCase: AraBoardUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.taxiRoomRepository
  ) private var taxiRoomRepository: TaxiRoomRepositoryProtocol?
  @ObservationIgnored @Injected(\.taxiLocationUseCase) private var taxiLocationUseCase: TaxiLocationUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.v2CourseUseCase
  ) private var courseUseCase: CourseUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.v2LectureUseCase
  ) private var lectureUseCase: LectureUseCaseProtocol?
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?

  // MARK: - Functions
  func fetchDepartments() async {
    guard let lectureUseCase else { return }

    // The Search tab keeps this view model for the app's lifetime, and interested departments can
    // be changed in Settings meanwhile, so they are re-read every time. The list itself loads once.
    async let interestedIDs = fetchInterestedDepartmentIDs()
    if departments.isEmpty {
      departmentState = .loading
      do {
        departments = try await lectureUseCase.fetchDepartmentOptions()
        departmentState = .loaded
      } catch {
        logger.error("Failed to load departments: \(error.localizedDescription, privacy: .public)")
        departmentState = .error(message: error.localizedDescription)
      }
    }
    interestedDepartmentIDs = await interestedIDs
  }

  /// Reloads every section for the current search.
  func scopedFetch() async {
    needsFullFetch = true
    needsCourseFetch = true
    fetchGeneration += 1
    resetCoursePaging()
    await fetchAll(generation: fetchGeneration)
  }

  func loadAraNextPage() async {
    guard !isLoadingMore && hasMorePages else { return }
    guard let araBoardUseCase else { return }

    isLoadingMore = true

    do {
      let nextPage = currentPage + 1
      let page = try await araBoardUseCase.fetchPosts(
        type: .all,
        page: nextPage,
        pageSize: pageSize,
        searchKeyword: searchText
      )
      self.currentPage = page.currentPage
      self.posts.append(contentsOf: page.results)
      self.hasMorePages = currentPage < totalPages
      self.state = .loaded
      self.isLoadingMore = false
    } catch {
      logger.error("Failed to load search results: \(error.localizedDescription, privacy: .public)")
      self.state = .error(message: error.localizedDescription)
      self.isLoadingMore = false
    }
  }

  func loadCoursesNextPage() async {
    // While loading, the list shows placeholder rows whose `onAppear` must not page anything.
    guard state == .loaded, hasMoreCourses, !isLoadingMoreCourses, let courseUseCase else { return }

    isLoadingMoreCourses = true
    defer { isLoadingMoreCourses = false }
    let generation = fetchGeneration

    do {
      let page = try await courseUseCase.searchCourse(request: request(for: lastCourseQuery, offset: courseOffset))
      guard generation == fetchGeneration else { return }
      let knownIDs = Set(courses.map(\.id))
      courses.append(contentsOf: page.filter { !knownIDs.contains($0.id) })
      courseOffset += page.count
      hasMoreCourses = page.count == Self.coursePageSize
    } catch {
      guard generation == fetchGeneration else { return }
      logger.error("Failed to load more courses: \(error.localizedDescription, privacy: .public)")
      hasMoreCourses = false
    }
  }

  // MARK: - Private
  private func scheduleSearch() {
    let keyword = self.keyword
    let courseQuery = self.courseQuery
    guard keyword != lastKeyword || courseQuery != lastCourseQuery else { return }

    if keyword != lastKeyword {
      needsFullFetch = true
    }
    if courseQuery != lastCourseQuery {
      needsCourseFetch = true
    }
    lastKeyword = keyword
    lastCourseQuery = courseQuery
    startFetch(debounced: true)
  }

  private func scopeDidChange() {
    let courseQuery = self.courseQuery
    if courseQuery != lastCourseQuery {
      lastCourseQuery = courseQuery
      needsCourseFetch = true
    }

    // Going back to All reloads every section.
    if searchScope == .all, !keyword.isEmpty {
      needsFullFetch = true
    }
    if needsFullFetch || (needsCourseFetch && showsCourses) {
      startFetch(debounced: false)
    } else {
      finishLoading()
    }
  }

  private func startFetch(debounced: Bool) {
    searchTask?.cancel()
    fetchGeneration += 1
    resetCoursePaging()

    guard hasCriteria else {
      courses.removeAll()
      posts.removeAll()
      taxiRooms.removeAll()
      sectionErrors.removeAll()
      state = .loaded
      return
    }
    state = .loading

    searchTask = Task { [weak self, generation = fetchGeneration] in
      if debounced {
        try? await Task.sleep(for: .milliseconds(350))
      }
      guard !Task.isCancelled, let self, generation == self.fetchGeneration else { return }
      if self.needsFullFetch {
        await self.fetchAll(generation: generation)
      } else {
        await self.fetchCoursesIfShown(generation: generation)
        guard generation == self.fetchGeneration else { return }
        self.finishLoading()
      }
    }
  }

  private func fetchAll(generation: Int) async {
    let keyword = self.keyword

    // Posts and rides are only ever matched by keyword.
    guard !keyword.isEmpty else {
      posts.removeAll()
      taxiRooms.removeAll()
      sectionErrors[.posts] = nil
      sectionErrors[.taxi] = nil
      hasMorePages = false
      needsFullFetch = false
      await fetchCoursesIfShown(generation: generation)
      guard generation == fetchGeneration else { return }
      finishLoading()
      return
    }
    state = .loading

    async let courseFetch: Void = fetchCoursesIfShown(generation: generation)
    async let postFetch = fetchPosts(matching: keyword)
    async let roomFetch = fetchRooms(matching: keyword)
    let (_, postResult, roomResult) = await (courseFetch, postFetch, roomFetch)
    guard generation == fetchGeneration else { return }

    switch postResult {
    case .success(let page):
      totalPages = page.pages
      currentPage = page.currentPage
      posts = page.results
      hasMorePages = currentPage < totalPages
      sectionErrors[.posts] = nil
    case .failure(let error):
      logger.error("Failed to search posts: \(error.localizedDescription, privacy: .public)")
      posts.removeAll()
      hasMorePages = false
      sectionErrors[.posts] = error.localizedDescription
    }

    switch roomResult {
    case .success(let rooms):
      taxiRooms = rooms
      sectionErrors[.taxi] = nil
    case .failure(let error):
      logger.error("Failed to search rides: \(error.localizedDescription, privacy: .public)")
      taxiRooms.removeAll()
      sectionErrors[.taxi] = error.localizedDescription
    }

    // What failed is tried again the next time the scope changes.
    needsFullFetch = sectionErrors[.posts] != nil || sectionErrors[.taxi] != nil
    finishLoading()
  }

  private func fetchPosts(matching keyword: String) async -> Result<AraPostPage, Error> {
    guard let araBoardUseCase else { return .failure(NetworkError.unauthorized) }
    do {
      return .success(try await araBoardUseCase.fetchPosts(
        type: .all,
        page: 1,
        pageSize: pageSize,
        searchKeyword: keyword
      ))
    } catch {
      return .failure(error)
    }
  }

  /// The rides with a title, or a place they leave from or go to, matching `keyword`.
  private func fetchRooms(matching keyword: String) async -> Result<[TaxiRoom], Error> {
    guard let taxiRoomRepository, let taxiLocationUseCase else { return .failure(NetworkError.unauthorized) }
    do {
      let rooms = try await taxiRoomRepository.fetchRooms()
      try await taxiLocationUseCase.fetchLocations()
      let locationIDs = Set(await taxiLocationUseCase.queryLocation(keyword).map(\.id))

      return .success(rooms.filter { room in
        locationIDs.contains(room.source.id)
          || locationIDs.contains(room.destination.id)
          || room.title.lowercased().contains(keyword.lowercased())
      })
    } catch {
      return .failure(error)
    }
  }

  /// Leaves courses stale in the Posts and Rides scopes; `needsCourseFetch` stays set, so they are
  /// fetched once a scope that lists them is chosen.
  private func fetchCoursesIfShown(generation: Int) async {
    guard showsCourses else { return }
    await fetchCourses(generation: generation)
  }

  private func fetchCourses(generation: Int) async {
    guard let courseUseCase else {
      sectionErrors[.courses] = NetworkError.unauthorized.localizedDescription
      return
    }
    let query = lastCourseQuery
    state = .loading

    do {
      let page = try await courseUseCase.searchCourse(request: request(for: query, offset: 0))
      guard generation == fetchGeneration else { return }
      self.courses = page
      self.courseOffset = page.count
      self.hasMoreCourses = page.count == Self.coursePageSize
      // The query may have changed meanwhile, if the scope was switched while this was in flight.
      self.needsCourseFetch = query != lastCourseQuery
      self.sectionErrors[.courses] = nil
    } catch {
      guard generation == fetchGeneration else { return }
      logger.error("Failed to load courses: \(error.localizedDescription, privacy: .public)")
      courses.removeAll()
      sectionErrors[.courses] = error.localizedDescription
    }
  }

  private func finishLoading() {
    let errors = shownSections.compactMap { sectionErrors[$0] }
    if let message = errors.first, errors.count == shownSections.count {
      state = .error(message: message)
    } else {
      state = .loaded
    }
  }

  /// Forgets the previous search's paging, so a load-more fired before the new first page arrives
  /// cannot pair the new query with the old offset.
  private func resetCoursePaging() {
    hasMoreCourses = false
    courseOffset = 0
  }

  private func request(for query: CourseQuery, offset: Int) -> CourseSearchRequest {
    CourseSearchRequest(
      keyword: query.keyword,
      filter: query.filter,
      period: query.period,
      limit: Self.coursePageSize,
      offset: offset
    )
  }

  // Only changes the order of the picker, so a failure here is not worth surfacing.
  private func fetchInterestedDepartmentIDs() async -> Set<Int> {
    guard let userUseCase else { return [] }

    if await userUseCase.otlUser == nil {
      try? await userUseCase.fetchOTLUser()
    }
    return Set(await userUseCase.otlUser?.interestedDepartments.map(\.id) ?? [])
  }
}
