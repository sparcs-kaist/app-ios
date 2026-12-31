//
//  PlaceReviewComposeView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 14/11/2026.
//

import SwiftUI
import PhotosUI
import BuddyDomain

/// The sheet for reviewing a place: stars to tap, room for a few words, then photos picked from
/// the library or taken on the spot. Stars are required; words and photos are not. Stays open until
/// the review is saved, so nothing written is lost to a bad connection.
struct PlaceReviewComposeView: View {
  /// As many photos as one review carries.
  private static let photoLimit = 5

  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  /// The user's own review to edit; nil to write a new one.
  let review: PlaceReview?

  @Environment(\.dismiss) private var dismiss
  @State private var rating: Int
  @State private var text: String
  @State private var photos: [PlacePhoto]

  @State private var pickedItems: [PhotosPickerItem] = []
  @State private var showsLibrary = false
  @State private var showsCamera = false
  @State private var isLoadingPhotos = false
  @State private var showsDeleteConfirmation = false
  @State private var isSaving = false
  @State private var errorMessage: String?

  private var remainingPhotos: Int {
    Self.photoLimit - photos.count
  }

  /// How many more characters fit, once that is few enough to matter.
  private var remainingCharacters: Int? {
    let remaining = PlaceReviewDraft.textLimit - text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count
    return remaining <= 40 ? remaining : nil
  }

  init(place: CampusPlace, viewModel: CampusMapViewModelProtocol, review: PlaceReview?) {
    self.place = place
    self.viewModel = viewModel
    self.review = review
    self._rating = State(initialValue: review?.rating ?? 0)
    self._text = State(initialValue: review?.text ?? "")
    self._photos = State(initialValue: review?.photos ?? [])
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 20) {
          VStack(spacing: 8) {
            StarRatingPicker(rating: $rating)
            Text(rating == 0 ? "Tap to Rate" : "\(rating) out of 5 stars", bundle: .module)
              .font(.footnote)
              .foregroundStyle(.secondary)
              .contentTransition(.numericText(value: Double(rating)))
              .animation(.snappy, value: rating)
              .accessibilityHidden(true)
          }
          .frame(maxWidth: .infinity)

          TextField(
            "",
            text: $text,
            prompt: Text("Share your thoughts on \(place.displayName)...", bundle: .module),
            axis: .vertical
          )
          .lineLimit(4...)
          .padding(14)
          .background(.fill.quaternary, in: .rect(cornerRadius: 16, style: .continuous))
          .overlay(alignment: .bottomTrailing) {
            if let remainingCharacters {
              Text(remainingCharacters, format: .number)
                .font(.caption.monospacedDigit())
                .foregroundStyle(remainingCharacters < 0 ? .red : .secondary)
                .padding(10)
            }
          }

          photoRow
        }
        .disabled(isSaving)
        .padding()
        .contentWidth()
      }
      .scrollDismissesKeyboard(.interactively)
      .navigationTitle(
        review == nil
          ? String(localized: "Write a Review", bundle: .module)
          : String(localized: "Edit Your Review", bundle: .module)
      )
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItemGroup(placement: .cancellationAction) {
          Button(role: .close) {
            dismiss()
          }
          if let review {
            Button(role: .destructive) {
              showsDeleteConfirmation = true
            } label: {
              Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
            .labelStyle(.iconOnly)
            .disabled(isSaving)
            .confirmationDialog(
              String(localized: "Delete Review", bundle: .module),
              isPresented: $showsDeleteConfirmation,
              titleVisibility: .visible
            ) {
              Button(String(localized: "Delete", bundle: .module), role: .destructive) {
                save { try await viewModel.deleteReview(review, for: place) }
              }
              Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
            } message: {
              Text("Your rating, review, and attached photos will be removed.", bundle: .module)
            }
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          if isSaving {
            ProgressView()
          } else {
            Button(role: .confirm) {
              save {
                try await viewModel.writeReview(for: place, replacing: review, rating: rating, text: text, photos: photos)
              }
            } label: {
              Label(
                String(localized: "Done", bundle: .module),
                systemImage: review == nil ? "arrow.up" : "checkmark"
              )
            }
            .disabled(rating == 0 || isLoadingPhotos || (remainingCharacters ?? 0) < 0)
          }
        }
      }
      .interactiveDismissDisabled(isSaving)
      .reviewErrorAlert($errorMessage)
      .photosPicker(
        isPresented: $showsLibrary,
        selection: $pickedItems,
        maxSelectionCount: max(remainingPhotos, 1),
        matching: .images
      )
      .onChange(of: pickedItems) {
        guard !pickedItems.isEmpty else { return }
        let items = pickedItems
        pickedItems = []
        Task { await attach(items) }
      }
      .fullScreenCover(isPresented: $showsCamera) {
        CameraPicker { image in
          attach(image)
        }
        .ignoresSafeArea()
      }
    }
  }

  /// Closes the sheet once `action` is through, or says why it isn't.
  private func save(_ action: @escaping () async throws -> Void) {
    isSaving = true
    Task {
      do {
        try await action()
        dismiss()
      } catch {
        errorMessage = error.localizedDescription
      }
      isSaving = false
    }
  }

  // MARK: - Photos

  /// The attached photos, each with a button to take it off, then the tile that adds more.
  private var photoRow: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(photos) { photo in
          PlacePhotoView(photo: photo, category: .building)
            .frame(width: 84, height: 84)
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .topTrailing) {
              Button {
                withAnimation(.snappy) { photos.removeAll { $0.id == photo.id } }
              } label: {
                Image(systemName: "xmark.circle.fill")
                  .font(.title3)
                  .symbolRenderingMode(.palette)
                  .foregroundStyle(.white, .black.opacity(0.6))
                  .padding(4)
              }
              .buttonStyle(.plain)
              .accessibilityLabel(Text("Remove Photo", bundle: .module))
            }
        }

        if remainingPhotos > 0 {
          Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
              Button(String(localized: "Take Photo", bundle: .module), systemImage: "camera") {
                showsCamera = true
              }
            }
            Button(String(localized: "Choose from Library", bundle: .module), systemImage: "photo.on.rectangle") {
              showsLibrary = true
            }
          } label: {
            VStack(spacing: 4) {
              if isLoadingPhotos {
                ProgressView()
              } else {
                Image(systemName: "camera.fill")
                  .font(.title3)
              }
              Text("Add Photo", bundle: .module)
                .font(.caption2.weight(.semibold))
            }
            .frame(width: 84, height: 84)
            .background(.fill.quaternary, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay {
              RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.tint.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4]))
            }
          }
          .disabled(isLoadingPhotos)
        }
      }
    }
    .scrollIndicators(.hidden)
    .scrollClipDisabled()
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Loads what was picked from the library, in the order picked, up to the limit.
  private func attach(_ items: [PhotosPickerItem]) async {
    isLoadingPhotos = true
    defer { isLoadingPhotos = false }
    for item in items.prefix(remainingPhotos) {
      guard let data = try? await item.loadTransferable(type: Data.self),
            let image = UIImage(data: data) else { continue }
      attach(image)
    }
  }

  /// Scales the image down, writes it to a temporary file and attaches it. The file is uploaded
  /// when the review is posted.
  private func attach(_ image: UIImage) {
    guard remainingPhotos > 0 else { return }
    let side: CGFloat = 1600
    let scale = min(1, side / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    let id = UUID().uuidString
    let url = FileManager.default.temporaryDirectory.appending(path: "review-\(id).jpg")
    guard let data = resized.jpegData(compressionQuality: 0.8), (try? data.write(to: url)) != nil else { return }
    withAnimation(.snappy) { photos.append(PlacePhoto(id: id, url: url)) }
  }
}

/// The system camera, for taking one photo. Hands the photo back and closes itself.
private struct CameraPicker: UIViewControllerRepresentable {
  let onCapture: (UIImage) -> Void

  @Environment(\.dismiss) private var dismiss

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

  func makeCoordinator() -> Coordinator {
    Coordinator(onCapture: onCapture, dismiss: dismiss)
  }

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let onCapture: (UIImage) -> Void
    private let dismiss: DismissAction

    init(onCapture: @escaping (UIImage) -> Void, dismiss: DismissAction) {
      self.onCapture = onCapture
      self.dismiss = dismiss
    }

    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      if let image = info[.originalImage] as? UIImage {
        onCapture(image)
      }
      dismiss()
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      dismiss()
    }
  }
}

#Preview {
  PlaceReviewComposeView(place: .mock, viewModel: CampusMapViewModel(), review: nil)
}
