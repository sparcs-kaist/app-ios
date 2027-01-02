//
//  FeedPostComposeViewModelTests.swift
//  BuddyFeature
//

import Testing
import UIKit
import PhotosUI
import SwiftUI
import Factory
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureFeed

@Suite("FeedPostComposeViewModel Tests", .serialized)
@MainActor
struct FeedPostComposeViewModelTests {
  private let first = PhotosPickerItem(itemIdentifier: "first")
  private let second = PhotosPickerItem(itemIdentifier: "second")

  init() {
    Container.shared.userUseCase.register { MockUserUseCase() }
    Container.shared.feedImageUseCase.register { nil }
    setupFeedTestDependencies()
  }

  @Test("A post can't be sent while its photos are loading")
  func waitsForPhotos() async {
    defer { tearDown() }
    let gate = AsyncStream<Void>.makeStream()
    let viewModel = FeedPostComposeViewModel { _ in
      for await _ in gate.stream { break }
      return UIImage()
    }

    viewModel.selectedItems = [first]
    #expect(viewModel.isLoadingImages)
    #expect(await viewModel.submitPost() == false)

    gate.continuation.yield()
    #expect(await eventually { !viewModel.isLoadingImages })
    #expect(viewModel.selectedImages.map(\.id) == ["first"])
  }

  @Test("Photos that can't be loaded are named as missing and can be picked again")
  func failedPhotos() async {
    defer { tearDown() }
    let viewModel = FeedPostComposeViewModel { [first] in $0 == first ? UIImage() : nil }

    viewModel.selectedItems = [first, second]
    #expect(await eventually { viewModel.isAlertPresented })
    #expect(viewModel.selectedItems == [first])
    #expect(viewModel.selectedImages.map(\.id) == ["first"])
    #expect(!viewModel.isLoadingImages)
  }

  @Test("Only something written or picked counts as a draft")
  func draft() {
    defer { tearDown() }
    let viewModel = FeedPostComposeViewModel { _ in nil }
    #expect(!viewModel.hasDraft)
    viewModel.text = " \n"
    #expect(!viewModel.hasDraft)
    viewModel.text = "Hello"
    #expect(viewModel.hasDraft)
    viewModel.text = ""
    viewModel.selectedItems = [first]
    #expect(viewModel.hasDraft)
  }

  private func tearDown() {
    tearDownFeedTestDependencies()
    Container.shared.userUseCase.reset()
    Container.shared.feedImageUseCase.reset()
  }

  private func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<200 {
      if condition() { return true }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
  }
}
