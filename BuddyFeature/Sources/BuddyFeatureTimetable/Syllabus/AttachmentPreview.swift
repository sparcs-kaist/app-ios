//
//  AttachmentPreview.swift
//  BuddyFeature
//

import QuickLook
import SwiftUI

/// A downloaded file in Quick Look, for a sheet.
///
/// `quickLookPreview(_:)` covers the full screen, and SwiftUI then rebuilds the sheets under it:
/// closing the preview closed the syllabus too.
struct AttachmentPreview: View {
  let file: URL

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      QuickLookView(file: file)
        .ignoresSafeArea()
        .navigationTitle(file.deletingPathExtension().lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
              dismiss()
            }
          }
          ToolbarItem(placement: .topBarTrailing) {
            ShareLink(item: file)
          }
        }
    }
  }
}

private struct QuickLookView: UIViewControllerRepresentable {
  let file: URL

  func makeUIViewController(context: Context) -> QLPreviewController {
    let controller = QLPreviewController()
    controller.dataSource = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: QLPreviewController, context: Context) { }

  func makeCoordinator() -> Coordinator {
    Coordinator(file: file)
  }

  final class Coordinator: NSObject, QLPreviewControllerDataSource {
    private let file: URL

    init(file: URL) {
      self.file = file
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
      file as NSURL
    }
  }
}
