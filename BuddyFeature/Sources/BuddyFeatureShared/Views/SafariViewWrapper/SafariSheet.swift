//
//  SafariSheet.swift
//  BuddyFeature
//

import SwiftUI
import SafariServices
import BuddyDomain

public extension View {
  /// Shows a web page in a sheet, until it is closed or a link opens something in the app.
  ///
  /// For a page opened from a sheet with a `preferredColorScheme`, even a nil one. With `SafariViewWrapper`
  /// in a SwiftUI sheet there, the whole app goes blank for a moment as the page loads; with UIKit
  /// presenting it, it doesn't.
  func safariSheet(url: Binding<URL?>) -> some View {
    background { SafariSheetPresenter(url: url) }
      .onReceive(NotificationCenter.default.publisher(for: .buddyInternalDeepLink)) { _ in
        url.wrappedValue = nil
      }
  }
}

private struct SafariSheetPresenter: UIViewControllerRepresentable {
  @Binding var url: URL?

  func makeUIViewController(context: Context) -> UIViewController {
    let controller = UIViewController()
    controller.view.isUserInteractionEnabled = false
    return controller
  }

  func updateUIViewController(_ controller: UIViewController, context: Context) {
    let coordinator = context.coordinator
    coordinator.url = $url
    if let url, coordinator.safari == nil {
      let safari = SFSafariViewController(url: url)
      safari.modalPresentationStyle = .pageSheet
      safari.delegate = coordinator
      safari.presentationController?.delegate = coordinator
      coordinator.safari = safari
      controller.present(safari, animated: true)
    } else if url == nil, let safari = coordinator.safari {
      coordinator.safari = nil
      safari.dismiss(animated: true)
    }
  }

  static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
    coordinator.safari?.dismiss(animated: true)
  }

  func makeCoordinator() -> Coordinator { Coordinator() }

  @MainActor
  final class Coordinator: NSObject, @MainActor SFSafariViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    var url: Binding<URL?>?
    var safari: SFSafariViewController?

    // Its own close button.
    func safariViewControllerDidFinish(_ controller: SFSafariViewController) { closed() }

    // Swiped down.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { closed() }

    private func closed() {
      safari = nil
      url?.wrappedValue = nil
    }
  }
}
