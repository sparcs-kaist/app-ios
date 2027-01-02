//
//  PlaceReviewLoadingTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Foundation
import Testing
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureMap

extension MapTests {
  @MainActor
  @Suite("Place reviews on screen")
  struct Reviews {
    private let place = CampusPlace(id: "p", name: "Cafe", nameKo: "카페", category: .cafe, latitude: 36.37, longitude: 127.36)

    private func review(_ id: String, rating: Int = 3, isMine: Bool = false) -> PlaceReview {
      PlaceReview(id: id, placeID: "p", authorName: id, rating: rating, text: "Words", createdAt: .now, isMine: isMine)
    }

    private func makeViewModel(_ server: MockPlaceReviewRepository) -> CampusMapViewModel {
      setupMapTestDependencies(reviews: server)
      return CampusMapViewModel()
    }

    /// Holds back the first list of reviews only, with the answer already settled.
    private func holdFirstLoad(of server: MockPlaceReviewRepository) -> Gate {
      let gate = Gate()
      server.onFetchWritten { [weak server] _ in
        server?.onFetchWritten { _ in }
        await gate.pass()
      }
      return gate
    }

    @Test("A rating given while the reviews load is still there once they have")
    func keepsARatingGivenMeanwhile() async throws {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a")])
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      let gate = holdFirstLoad(of: server)
      let stale = Task { await viewModel.loadReviews(for: place, sort: nil) }
      await gate.someoneWaits()
      try await viewModel.rate(place, stars: 5)
      gate.open()
      await stale.value
      await viewModel.reviewReload?.value

      #expect(viewModel.reviews(for: place).changeableRating?.rating == 5)
      #expect(viewModel.reviews(for: place).summary?.count == 2)
    }

    @Test("Writing, rating and deleting don't wait for the reviews to load again")
    func changesWithoutWaitingForTheReload() async throws {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a")])
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      // Each of these would hang here if it waited.
      let gate = Gate()
      server.onFetchWritten { _ in await gate.pass() }
      try await viewModel.writeReview(for: place, rating: 4, text: "Good", photos: [])
      let written = try #require(viewModel.reviews(for: place).mine.first)
      #expect(written.text == "Good")
      try await viewModel.deleteReview(written, for: place)
      #expect(viewModel.reviews(for: place).mine.isEmpty)
      try await viewModel.rate(place, stars: 2)
      try await viewModel.rate(place, stars: 5)
      #expect(viewModel.reviews(for: place).changeableRating?.rating == 5)

      gate.open()
      await viewModel.reviewReload?.value
      #expect(viewModel.reviews(for: place).changeableRating?.rating == 5)
      #expect(viewModel.reviews(for: place).summary?.count == 2)
    }

    @Test("An upvote given while the reviews load isn't undone by them")
    func keepsAnUpvoteGivenMeanwhile() async throws {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a")])
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      let gate = holdFirstLoad(of: server)
      let stale = Task { await viewModel.loadReviews(for: place, sort: nil) }
      await gate.someoneWaits()
      await viewModel.toggleUpvote(viewModel.reviews(for: place).listed[0])
      gate.open()
      await stale.value

      let shown = try #require(viewModel.reviews(for: place).listed.first)
      #expect(shown.isUpvoted && shown.upvotes == 1)
    }

    @Test("Reviews that arrive while an upvote is on its way keep it")
    func keepsAnUpvoteOnItsWay() async throws {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a")])
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      let gate = Gate()
      server.onUpvote { await gate.pass() }
      let upvote = Task { await viewModel.toggleUpvote(viewModel.reviews(for: place).listed[0]) }
      await gate.someoneWaits()
      await viewModel.loadReviews(for: place, sort: nil)
      #expect(viewModel.reviews(for: place).listed.first?.isUpvoted == true)

      gate.open()
      await upvote.value
      #expect(viewModel.reviews(for: place).listed.first?.upvotes == 1)
    }

    @Test("The order picked last is the one shown, whichever arrives last")
    func showsTheLastOrder() async {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("low", rating: 1), review("high", rating: 5)])
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      let gate = holdFirstLoad(of: server)
      let slow = Task { await viewModel.loadReviews(for: place, sort: .critical) }
      await gate.someoneWaits()
      await viewModel.loadReviews(for: place, sort: .favorable)
      gate.open()
      await slow.value

      #expect(viewModel.reviews(for: place).sort == .favorable)
      #expect(viewModel.reviews(for: place).listed.map(\.id) == ["high", "low"])
    }

    @Test("A page that couldn't be loaded waits to be asked for again")
    func triesAFailedPageAgain() async {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a"), review("b"), review("c")])
      server.pageSize = 2
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      server.error = TestError.testFailure
      await viewModel.loadMoreReviews(for: place)
      #expect(viewModel.reviews(for: place).hasNextPageFailed)
      #expect(viewModel.reviews(for: place).listed.map(\.id) == ["a", "b"])

      server.error = nil
      await viewModel.loadMoreReviews(for: place)
      #expect(!viewModel.reviews(for: place).hasNextPageFailed)
      #expect(viewModel.reviews(for: place).listed.map(\.id) == ["a", "b", "c"])
      #expect(viewModel.reviews(for: place).nextCursor == nil)
    }

    @Test("Reviews already here stay when loading them again fails, and can still be added to")
    func keepsReviewsWhenARefreshFails() async {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a")])
      let viewModel = makeViewModel(server)
      await viewModel.loadReviews(for: place, sort: nil)

      server.error = TestError.testFailure
      await viewModel.loadReviews(for: place, sort: nil)

      #expect(viewModel.reviews(for: place).phase == .loaded)
      #expect(viewModel.reviews(for: place).isMineKnown)
      #expect(viewModel.reviews(for: place).listed.map(\.id) == ["a"])
    }

    @Test("Reviews that never loaded say so, and nobody can rate without knowing their own")
    func tellsOfAFirstFailure() async {
      defer { tearDownMapTestDependencies() }
      let server = MockPlaceReviewRepository([review("a", isMine: true)])
      server.error = TestError.testFailure
      let viewModel = makeViewModel(server)

      await viewModel.loadReviews(for: place, sort: nil)
      #expect(viewModel.reviews(for: place).phase == .failed)
      #expect(!viewModel.reviews(for: place).isMineKnown)

      server.error = nil
      await viewModel.loadReviews(for: place, sort: nil)
      #expect(viewModel.reviews(for: place).phase == .loaded)
      #expect(viewModel.reviews(for: place).mine.map(\.id) == ["a"])
    }
  }
}
