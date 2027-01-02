//
//  FeedSettingsView.swift
//  BuddyFeature
//
//  Created by 하정우 on 2/20/26.
//

import Foundation
import SwiftUI
import PhotosUI
import UIKit
import NukeUI
import BuddyDomain
import BuddyPreviewSupport
import FirebaseAnalytics

struct FeedSettingsView: View {
  @State private var viewModel: FeedSettingsViewModelProtocol
  
  @Environment(\.dismiss) private var dismiss
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  
  init(viewModel: FeedSettingsViewModelProtocol = FeedSettingsViewModel()) {
    self.viewModel = viewModel
  }
  
  var body: some View {
    List {
      switch viewModel.state {
      case .loading:
        loadingView
          .redacted(reason: .placeholder)
      case .loaded:
        loadedView
      case .error(let message):
        ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "wifi.exclamationmark", description: Text(message))
      }
    }
    .analyticsScreen(name: "Feed Settings", class: String(describing: Self.self))
    .disabled(viewModel.isUpdatingProfile)
    .task {
      await viewModel.fetchUser()
    }
    .navigationTitle(String(localized: "Feed", bundle: .module))
    .navigationBarBackButtonHidden(viewModel.isUpdatingProfile)
    .toolbar {
      ToolbarItem(placement: .confirmationAction, content: {
        Button(role: .confirm, action: {
          Task {
            guard await viewModel.updateProfile() else { return }
            dismiss()
          }
        }, label: {
          if viewModel.isUpdatingProfile {
            ProgressView()
          } else {
            // A titled label rather than a bare image, so a bar that shows items as text, such as
            // the vertical bar on iPhone Duo, has a title to show.
            Label(String(localized: "Done", bundle: .module), systemImage: "checkmark")
          }
        })
        .disabled(!editButtonEnabled || viewModel.isUpdatingProfile)
      })
    }
    .alert(
      viewModel.alertState?.title ?? String(localized: "Error", bundle: .module),
      isPresented: $viewModel.isAlertPresented,
      actions: {
        Button(String(localized: "Okay", bundle: .module), role: .close) {
          dismiss()
        }
      }, message: {
        Text(viewModel.alertState?.message ?? String(localized: "Unexpected Error", bundle: .module))
      }
    )
  }
  
  @ViewBuilder
  private var loadingView: some View {
    Section {
      placeholderImage
    }
    .frame(maxWidth: .infinity)
    .listRowBackground(Color.clear)
    RowElementView(title: "Nickname", content: "Nickname")
    RowElementView(title: "Karma", content: "0")
  }
  
  @ViewBuilder
  private var loadedView: some View {
    Section {
      profileImage
        .aspectRatio(contentMode: .fill)
        .clipShape(Circle())
        .frame(width: avatarSize, height: avatarSize)
        .overlay(alignment: .bottomTrailing) {
          PhotosPicker(
            selection: $viewModel.selectedProfileImageItem,
            matching: .images
          ) {
            Image(systemName: "pencil.circle.fill")
              .symbolRenderingMode(.multicolor)
              .font(.system(size: 45))
              .foregroundStyle(Color.accentColor)
          }
          .frame(width: 45, height: 45)
        }
        .overlay(alignment: .bottomLeading) {
          Button(action: {
            Task {
              await viewModel.removeProfileImage()
            }
          }) {
            Image(systemName: "trash.circle.fill")
              .symbolRenderingMode(.multicolor)
              .font(.system(size: 45))
              .foregroundStyle(Color.accentColor)
          }
          .frame(width: 45, height: 45)
        }
    }
    .frame(maxWidth: .infinity)
    .listRowBackground(Color.clear)
    .buttonStyle(.plain)
    Section {
      HStack {
        Text("Nickname", bundle: .module)
        Spacer()
        TextField(String(localized: "Nickname", bundle: .module), text: $viewModel.nickname)
          .autocorrectionDisabled(true)
          .multilineTextAlignment(.trailing)
          .foregroundStyle(.secondary)
      }
      RowElementView(title: "Karma", content: "\(viewModel.feedUser?.karma ?? 0)")
    } footer: {
      Text("Tap your nickname to change it.", bundle: .module)
    }
  }
  
  /// Smaller on a short screen, such as an iPhone in landscape or the outer display of iPhone Duo,
  /// where a 200pt avatar would fill most of the height and push the nickname field off screen.
  private var avatarSize: CGFloat {
    verticalSizeClass == .compact ? 120 : 200
  }
  
  private var placeholderImage: some View {
    Circle()
      .fill(Color.secondarySystemGroupedBackground)
      .frame(width: avatarSize, height: avatarSize)
      .overlay {
        Text(verbatim: "😀")
          .font(.largeTitle)
      }
  }
  
  private var errorImage: some View {
    Circle()
      .fill(Color.secondarySystemGroupedBackground)
      .frame(width: avatarSize, height: avatarSize)
      .overlay {
        Image(systemName: "exclamationmark.triangle.fill")
          .font(.largeTitle)
      }
  }
  
  private var profileImage: some View {
    Group {
      switch viewModel.profileImageState {
      case .noChange:
        lazyProfileImage
      case .removed:
        placeholderImage
      case .updated(let uiImage):
        Image(uiImage: uiImage)
          .resizable()
      case .loading:
        ProgressView()
      case .error:
        errorImage
      }
    }
    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
  }
  
  @ViewBuilder private var lazyProfileImage: some View {
    if let imageURL = viewModel.profileImageURL {
      LazyImage(url: imageURL) { state in
        if let image = state.image {
          image
            .resizable()
        } else {
          ProgressView()
        }
      }
    } else {
      placeholderImage
    }
  }
  
  private var editButtonEnabled: Bool {
    guard !viewModel.nickname.isEmpty else { return false }
    guard let user = viewModel.feedUser else { return false }
    
    let isImageChanged: Bool
    
    switch viewModel.profileImageState {
    case .updated, .removed:
      isImageChanged = true
    case .noChange:
      isImageChanged = false
    case .error, .loading:
      return false // block uploading
    }
    
    let isNicknameChanged = viewModel.nickname != user.nickname
    
    return isImageChanged || isNicknameChanged
  }
}

#if DEBUG
#Preview("Loading State") {
  @Previewable @State var viewModel = PreviewFeedSettingsViewModel()
  viewModel.state = .loading
  
  return NavigationStack {
    FeedSettingsView(viewModel: viewModel)
  }
}

#Preview("Loaded State") {
  @Previewable @State var viewModel = PreviewFeedSettingsViewModel()
  
  NavigationStack {
    FeedSettingsView(viewModel: viewModel)
  }
}

#Preview("Error State") {
  @Previewable @State var viewModel = PreviewFeedSettingsViewModel()
  viewModel.state = .error(message: "Test Error")
  
  return NavigationStack {
    FeedSettingsView(viewModel: viewModel)
  }
}

#Preview("Photo Picker Failure") {
  @Previewable @State var viewModel = PreviewFeedSettingsViewModel()
  viewModel.profileImageState = .error(message: "Failed to pick an image.")
  
  return NavigationStack {
    FeedSettingsView(viewModel: viewModel)
  }
}

#Preview("Upload Failure") {
  @Previewable @State var viewModel = PreviewFeedSettingsViewModel()
  viewModel.alertState = .init(title: "Network Error", message: "Failed to upload settings.")
  viewModel.isAlertPresented = true
  
  return NavigationStack {
    FeedSettingsView(viewModel: viewModel)
  }
}
#endif
