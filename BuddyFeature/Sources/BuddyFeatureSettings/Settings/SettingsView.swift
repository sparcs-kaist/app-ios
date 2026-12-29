//
//  SettingsView.swift
//  soap
//
//  Created by 하정우 on 7/23/25.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureMap
import BuddyFeaturePost
import BuddyFeatureTimetable
import FirebaseAnalytics
import ChannelIOFront
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "SettingsView")

public struct SettingsView: View {
  @Environment(\.openURL) private var openURL
  @Environment(\.dismiss) private var dismiss
  @State private var viewModel: SettingsViewModel
  @State private var showLogoutError: Bool = false
  @State private var showSignOutConfirmation: Bool = false
  @State private var isSigningOut: Bool = false
  @State private var isCrashlyticsEnabled: Bool = false
  @State private var showCreditView: Bool = false

  public init(_ viewModel: SettingsViewModel = .init()) {
    self.viewModel = viewModel
  }
  
  public var body: some View {
    NavigationStack {
      List {
        Section(header: Text("Miscellaneous", bundle: .module)) {
          appSettings
        }
        
        // One section per service, each holding everything that service lets you set, its icons in
        // the service's key colour.
        Section(header: Text("Feed", bundle: .module)) {
          NavigationLink { FeedSettingsView() } label: {
            SettingsLabel(String(localized: "Profile", bundle: .module), systemImage: "person.fill", color: .feed)
          }
        }

        Section(header: Text("OTL", bundle: .module)) {
          NavigationLink { TimetableSettingsView() } label: {
            SettingsLabel(String(localized: "Settings", bundle: .module), systemImage: "gearshape.fill", color: .otl)
          }
          NavigationLink { MyReviewsView() } label: {
            SettingsLabel(String(localized: "My Reviews", bundle: .module), systemImage: "square.and.pencil", color: .otl)
          }
          NavigationLink { TimetableThemeSettingsView() } label: {
            SettingsLabel(String(localized: "Timetable Theme", bundle: .module), systemImage: "paintpalette.fill", color: .otl)
          }
        }

        Section(header: Text("Ara", bundle: .module)) {
          NavigationLink { AraSettingsView() } label: {
            SettingsLabel(String(localized: "Profile", bundle: .module), systemImage: "person.fill", color: .ara)
          }
          NavigationLink { BoardSectionsSettingsView() } label: {
            SettingsLabel(String(localized: "Board Sections", bundle: .module), systemImage: "square.grid.2x2.fill", color: .ara)
          }
          NavigationLink { BlockedUsersView() } label: {
            SettingsLabel(String(localized: "Blocked Users", bundle: .module), systemImage: "hand.raised.fill", color: .ara)
          }
        }

        Section(header: Text("Map", bundle: .module)) {
          NavigationLink { CampusMapStyleSettingsView() } label: {
            SettingsLabel(String(localized: "Map Style", bundle: .module), systemImage: "map.fill", color: .green)
          }
        }

        Section(header: Text("Taxi", bundle: .module)) {
          NavigationLink { TaxiSettingsView() } label: {
            SettingsLabel(String(localized: "Profile", bundle: .module), systemImage: "car.fill", color: .taxi)
          }
        }

        Section {
          Group {
            Button {
              ChannelIO.showMessenger()
            } label: {
              SettingsLabel(String(localized: "Chat with Us", bundle: .module), systemImage: "bubble.left.and.text.bubble.right.fill", color: .green)
            }
            Button {
              if let url = URL(string: "mailto:buddy@sparcs.org"), UIApplication.shared.canOpenURL(url) {
                openURL(url)
              }
            } label: {
              SettingsLabel(String(localized: "Send Feedback", bundle: .module), systemImage: "envelope.fill", color: .cyan)
            }
          }
          // Buttons would otherwise tint their title like a link.
          .foregroundStyle(.primary)
        }
        
        Section() {
          terms
        }
        
        #if DEBUG
        // Debug builds only, whichever server they use.
        Section {
          NavigationLink {
            DebugSettingsView(viewModel: viewModel)
          } label: {
            SettingsLabel(String(localized: "Debug Settings", bundle: .module), systemImage: "hammer.fill", color: .brown)
          }
        }
        #endif

        // Like Settings' own Sign Out: centred red text, without an icon.
        Section {
          Button(role: .destructive) {
            showSignOutConfirmation = true
          } label: {
            if isSigningOut {
              ProgressView()
            } else {
              Text("Sign Out", bundle: .module)
            }
          }
          .foregroundStyle(.red)
          .frame(maxWidth: .infinity)
          .disabled(isSigningOut)
          .confirmationDialog(
            String(localized: "Sign out of Buddy?", bundle: .module),
            isPresented: $showSignOutConfirmation,
            titleVisibility: .visible
          ) {
            Button(String(localized: "Sign Out", bundle: .module), role: .destructive, action: signOut)
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
          }
        }
      }
      .navigationTitle(Text("Settings", bundle: .module))
      .toolbar {
        // Presented as a sheet; swiping down is not the only way out, and a vertical bar such as
        // the one on iPhone Duo's outer display has no drag indicator to hint at it.
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
            dismiss()
          }
        }
      }
      .alert(String(localized: "Error", bundle: .module), isPresented: $showLogoutError) {
        Button(role: .confirm) { }
      } message: {
        Text("An error occurred while signing out. Please try again later.", bundle: .module)
      }
      .navigationDestination(isPresented: $showCreditView) {
        CreditView()
      }
    }
    .analyticsScreen(name: "Settings", class: String(describing: Self.self))
  }
  
  private func signOut() {
    guard !isSigningOut else { return }
    isSigningOut = true
    Task {
      defer { isSigningOut = false }
      do {
        try await viewModel.signOut()
      } catch {
        logger.error("Failed to sign out: \(error.localizedDescription, privacy: .public)")
        showLogoutError = true
      }
    }
  }

  private var appSettings: some View {
    Group {
      NavigationLink {
        NotificationSettingsView()
      } label: {
        SettingsLabel(String(localized: "Notifications", bundle: .module), systemImage: "bell.badge.fill", color: .red)
      }

      Button {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          openURL(url)
        }
      } label: {
        SettingsLabel(String(localized: "Change Language", bundle: .module), systemImage: "globe", color: .blue)
      }
    }
    // Buttons would otherwise tint their title like a link.
    .foregroundStyle(.primary)
  }
  
  private var terms: some View {
    Group {
      Button {
        openURL(Constants.privacyPolicyURL)
      } label: {
        SettingsLabel(String(localized: "Privacy Policy", bundle: .module), systemImage: "lock.fill", color: .blue)
      }
      Button {
        openURL(Constants.termsOfUseURL)
      } label: {
        SettingsLabel(String(localized: "Terms of Use", bundle: .module), systemImage: "doc.text.fill", color: .gray)
      }
      Button {
        showCreditView = true
      } label: {
        SettingsLabel(String(localized: "Acknowledgements", bundle: .module), systemImage: "heart.fill", color: .pink)
      }
      NavigationLink {
        LicencesView()
      } label: {
        SettingsLabel(String(localized: "Open-Source Licences", bundle: .module), systemImage: "chevron.left.forwardslash.chevron.right", color: .indigo)
      }
    }
    .foregroundStyle(.primary)
  }
}

/// A row's title with a white symbol on a coloured rounded square, as in the Settings app.
struct SettingsLabel: View {
  private let title: String
  private let systemImage: String
  private let color: Color

  init(_ title: String, systemImage: String, color: Color) {
    self.title = title
    self.systemImage = systemImage
    self.color = color
  }

  var body: some View {
    Label {
      Text(title)
    } icon: {
      Image(systemName: systemImage)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: 30, height: 30)
        .background(color.gradient, in: .rect(cornerRadius: 8))
    }
  }
}

#Preview {
  SettingsView()
}
