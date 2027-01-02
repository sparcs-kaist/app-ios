//
//  PostBookmarkTests.swift
//  BuddyFeature
//

import Testing
import BuddyTestSupport
@testable import BuddyFeaturePost
@testable import BuddyDomain

extension PostFeatureTests {
  @Suite("Post bookmark")
  @MainActor
  struct PostBookmarkTests {
    @Test("Removes the bookmark the post came with")
    func removesExisting() async {
      let useCase = MockAraBoardUseCase()
      setupPostTestDependencies(araBoardUseCase: useCase)
      defer { tearDownPostTestDependencies() }
      let viewModel = PostViewModel(post: AraFixtures.post(id: 1, scrapID: 10))

      await viewModel.toggleBookmark()

      #expect(!viewModel.myScrap)
      #expect(useCase.removedBookmarkIDs == [10])
      #expect(useCase.fetchPostCallCount == 0)
    }

    @Test("Removes a bookmark just added, by the number it was given")
    func removesJustAdded() async {
      let useCase = MockAraBoardUseCase()
      useCase.fetchPostResult = .success(AraFixtures.post(id: 1, scrapID: 20))
      setupPostTestDependencies(araBoardUseCase: useCase)
      defer { tearDownPostTestDependencies() }
      // Starts bookmarked as 10, so that number must not be used again after removing it.
      let viewModel = PostViewModel(post: AraFixtures.post(id: 1, scrapID: 10))

      await viewModel.toggleBookmark()
      await viewModel.toggleBookmark()
      #expect(viewModel.myScrap)
      await viewModel.toggleBookmark()

      #expect(!viewModel.myScrap)
      #expect(useCase.removedBookmarkIDs == [10, 20])
    }

    @Test("Stays bookmarked when its number can't be found out")
    func lookUpFails() async {
      let useCase = MockAraBoardUseCase()
      useCase.fetchPostResult = .failure(TestError.testFailure)
      setupPostTestDependencies(araBoardUseCase: useCase)
      defer { tearDownPostTestDependencies() }
      let viewModel = PostViewModel(post: AraFixtures.post(id: 1))

      await viewModel.toggleBookmark()
      await viewModel.toggleBookmark()

      #expect(viewModel.myScrap)
      #expect(useCase.removedBookmarkIDs.isEmpty)
    }
  }
}
