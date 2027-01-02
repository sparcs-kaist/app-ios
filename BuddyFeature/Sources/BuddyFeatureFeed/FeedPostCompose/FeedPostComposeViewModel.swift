//
//  FeedPostComposeViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 20/08/2025.
//

import SwiftUI
import Observation
import Factory
import PhotosUI
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "FeedPostComposeViewModel")

@MainActor
protocol FeedPostComposeViewModelProtocol: Observable {
  var feedUser: FeedUser? { get }
  var text: String { get  set }
  var selectedComposeType: FeedPostComposeViewModel.ComposeType { get set }
  var selectedItems: [PhotosPickerItem] { get set }
  var selectedImages: [FeedPostPhotoItem] { get set }

  var alertState: AlertState? { get }
  var isAlertPresented: Bool { get set }
  var isUploading: Bool { get }
  /// Whether photos that were picked are still being loaded, and would be missing from a post.
  var isLoadingImages: Bool { get }
  /// Whether anything has been written or picked that closing would lose.
  var hasDraft: Bool { get }

  func fetchFeedUser() async
  func writePost() async throws
  func submitPost() async -> Bool
  func handleException(_ error: Error)
}

@Observable
class FeedPostComposeViewModel: FeedPostComposeViewModelProtocol {
  enum ComposeType: Int, Hashable, CaseIterable, Identifiable {
    case publicly = 0
    case anonymously = 1

    var id: Self { self }

    func prettyString(nickname: String?) -> String {
      switch self {
      case .anonymously:
        return String(localized: "Anonymous", bundle: .module)
      case .publicly:
        return nickname ?? ""
      }
    }
  }

  // MARK: - Properties
  var feedUser: FeedUser?
  var text: String = ""
  var selectedComposeType: ComposeType = .anonymously
  var selectedItems: [PhotosPickerItem] = [] {
    didSet {
      guard selectedItems != oldValue, !isRemovingFailedItems else { return }
      loadImages()
    }
  }
  var selectedImages: [FeedPostPhotoItem] = []

  var alertState: AlertState? = nil
  var isAlertPresented: Bool = false
  var isUploading: Bool = false
  private(set) var isLoadingImages: Bool = false

  var hasDraft: Bool {
    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedItems.isEmpty
  }

  @ObservationIgnored private var imageLoading: Task<Void, Never>?
  @ObservationIgnored private var isRemovingFailedItems = false
  @ObservationIgnored private let loadImage: @MainActor @Sendable (PhotosPickerItem) async -> UIImage?

  init(loadImage: @escaping @MainActor @Sendable (PhotosPickerItem) async -> UIImage? = FeedPostComposeViewModel.loadUIImage) {
    self.loadImage = loadImage
  }

  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.feedImageUseCase
  ) private var feedImageUseCase: FeedImageUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.feedPostUseCase
  ) private var feedPostUseCase: FeedPostUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.crashlyticsService
  ) private var crashlyticsService: CrashlyticsServiceProtocol?
  @ObservationIgnored @Injected(
    \.analyticsService
  ) private var analyticsService: AnalyticsServiceProtocol?

  // MARK: - Functions
  func fetchFeedUser() async {
    guard let userUseCase else { return }

    self.feedUser = await userUseCase.feedUser
  }

  func writePost() async throws {
    guard let feedImageUseCase, let feedPostUseCase else { return }

    // Run uploads concurrently
    let uploadedImages: [FeedImage] = try await withThrowingTaskGroup(
      of: (Int, FeedImage).self
    ) { group in
      for (idx, item) in selectedImages.enumerated() {
        group.addTask {
          let image = try await feedImageUseCase.uploadPostImage(item: item)
          return (idx, image)
        }
      }

      var ordered = Array<FeedImage?>(repeating: nil, count: selectedImages.count)
      for try await (idx, image) in group {
        ordered[idx] = image
      }
      // All succeeded -> unwrap in order
      return ordered.compactMap { $0 }
    }

    let request = FeedCreatePost(
      content: text,
      isAnonymous: selectedComposeType == .anonymously,
      images: uploadedImages
    )
    try await feedPostUseCase.writePost(request: request)
  }

  func submitPost() async -> Bool {
    guard !isUploading, !isLoadingImages else { return false }
    isUploading = true
    defer { isUploading = false }

    do {
      try await writePost()
      analyticsService?.logEvent(
        FeedPostComposeViewEvent.postSubmitted(
          isAnonymous: selectedComposeType == .anonymously,
          imageCount: selectedImages.count
        )
      )
      return true
    } catch {
      logger.error("Failed to write post: \(error.localizedDescription, privacy: .public)")
      alertState = .init(
        title: String(localized: "Unable to write post.", bundle: .module),
        message: error.localizedDescription
      )
      isAlertPresented = true
      return false
    }
  }

  private func loadImages() {
    // A newer selection replaces one still loading, which would otherwise finish last and win.
    imageLoading?.cancel()
    isLoadingImages = true
    imageLoading = Task { await loadImagesAndReconcile(selectedItems) }
  }

  private func loadImagesAndReconcile(_ selectedItems: [PhotosPickerItem]) async {
    var loaded: [FeedPostPhotoItem] = []
    var failedItems: [PhotosPickerItem] = []

    await withTaskGroup(of: (index: Int, item: FeedPostPhotoItem?)?.self) { group in
      for (idx, pickerItem) in selectedItems.enumerated() {
        group.addTask {
          guard let id = pickerItem.itemIdentifier else {
            if let img = await self.loadImage(pickerItem) {
              return (
                idx,
                FeedPostPhotoItem(id: UUID().uuidString, image: img, spoiler: false, description: "")
              )
            }
            return (idx, nil)
          }

          if let img = await self.loadImage(pickerItem) {
            return (idx, FeedPostPhotoItem(id: id, image: img, spoiler: false, description: ""))
          }
          return (idx, nil)
        }
      }

      var temp = Array<FeedPostPhotoItem?>(repeating: nil, count: selectedItems.count)
      for await result in group {
        if let (idx, item) = result {
          temp[idx] = item
        }
      }
      loaded = temp.compactMap { $0 }
      failedItems = zip(selectedItems, temp).filter { $0.1 == nil }.map(\.0)
    }

    guard !Task.isCancelled else { return }
    self.selectedImages = reconcile(new: loaded, current: self.selectedImages)
    isLoadingImages = false

    guard !failedItems.isEmpty else { return }
    // No longer ticked in the picker, so that they can be picked again.
    isRemovingFailedItems = true
    self.selectedItems.removeAll { failedItems.contains($0) }
    isRemovingFailedItems = false
    alertState = .init(
      title: String(localized: "Unable to Add Photos", bundle: .module),
      message: String(localized: "Some photos couldn't be loaded. Try adding them again.", bundle: .module)
    )
    isAlertPresented = true
  }

  private func reconcile(new: [FeedPostPhotoItem], current: [FeedPostPhotoItem]) -> [FeedPostPhotoItem] {
    let byId = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
    return new.map { fresh in
      if let old = byId[fresh.id] {
        return FeedPostPhotoItem(
          id: fresh.id,
          image: fresh.image,
          spoiler: old.spoiler,
          description: old.description
        )
      } else {
        return fresh
      }
    }
  }

  private static func loadUIImage(from item: PhotosPickerItem) async -> UIImage? {
    if let data = try? await item.loadTransferable(type: Data.self),
       let uiImage = UIImage(data: data) {
      return uiImage
    }

    return nil
  }

  func handleException(_ error: Error) {
    crashlyticsService?.recordException(error: error)
  }
}
