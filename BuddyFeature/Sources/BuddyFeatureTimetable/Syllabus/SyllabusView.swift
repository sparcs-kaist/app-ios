//
//  SyllabusView.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain
import BuddyFeatureShared

/// A lecture's syllabus, from KAIST's own site.
struct SyllabusView: View {
  let lecture: Lecture
  let url: URL

  private enum Phase: Equatable {
    case loading
    case opened
    /// KAIST's page as it is, when the syllabus didn't open.
    case listed
    case failed(message: String)
  }

  @State private var phase: Phase = .loading
  @State private var page = SyllabusWebView.Page()
  @State private var website: URL?
  @State private var attachments: [String] = []
  /// When the attachment being fetched was asked for.
  @State private var downloadStart: Date?
  @State private var downloadError: String?
  /// What's open over the syllabus.
  @State private var attachment: URL?
  @State private var link: URL?
  @Environment(\.dismiss) private var dismiss

  /// How long to wait for the syllabus before showing the page however far it got.
  private static let patience: Duration = .seconds(15)

  private var hasButtons: Bool {
    phase == .opened && (website != nil || !attachments.isEmpty)
  }

  var body: some View {
    NavigationStack {
      Group {
        if case .failed(let message) = phase {
          LoadFailedView(String(localized: "Unable to Load Syllabus", bundle: .module), message: message) { phase = .loading }
        } else {
          webPage
        }
      }
      .navigationTitle(Text("Syllabus", bundle: .module))
      .navigationSubtitle(lecture.name)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
            dismiss()
          }
        }
        if hasButtons {
          bottomBar
        }
      }
      .alert(
        String(localized: "Unable to Open Attachment", bundle: .module),
        isPresented: Binding { downloadError != nil } set: { if !$0 { downloadError = nil } },
        presenting: downloadError
      ) { _ in
        Button(String(localized: "Okay", bundle: .module), role: .close) { }
      } message: { message in
        Text(message)
      }
    }
    // KAIST's page is white in dark mode too, and the bars are over it.
    .preferredColorScheme(phase == .opened || phase == .listed ? .light : nil)
    .sheet(item: $attachment) { file in
      AttachmentPreview(file: file)
        .dismissesOnDeepLink()
    }
    .sheet(item: $link) { url in
      SafariViewWrapper(url: url)
        .dismissesOnDeepLink()
    }
  }

  @ToolbarContentBuilder
  private var bottomBar: some ToolbarContent {
    if let website {
      ToolbarItem(placement: .bottomBar) {
        Button { link = website } label: {
          // A bar shows only the symbol of a `Label`.
          HStack(spacing: 6) {
            Image(systemName: "safari")
              .accessibilityHidden(true)
            Text("Website", bundle: .module)
          }
          .padding(.horizontal, 4)
        }
      }
      .horizontalOnly()
    }
    ToolbarSpacer(.flexible, placement: .bottomBar)
      .horizontalOnly()
    if !attachments.isEmpty {
      ToolbarItem(placement: .bottomBar) {
        attachmentButton
      }
      .horizontalOnly()
    }
  }

  @ViewBuilder
  private var attachmentButton: some View {
    Group {
      if attachments.count == 1 {
        Button { download(at: 0) } label: { attachmentLabel }
      } else {
        Menu {
          ForEach(attachments.indices, id: \.self) { index in
            Button(attachments[index]) { download(at: index) }
          }
        } label: {
          attachmentLabel
        }
      }
    }
    .disabled(downloadStart != nil)
    .task(id: downloadStart) {
      // The page explains some failures itself, without the app hearing of them.
      guard downloadStart != nil else { return }
      try? await Task.sleep(for: Self.patience)
      if !Task.isCancelled { downloadStart = nil }
    }
  }

  private var attachmentLabel: some View {
    HStack(spacing: 6) {
      Image(systemName: "doc.text")
        .accessibilityHidden(true)
        .opacity(downloadStart == nil ? 1 : 0)
        .overlay {
          if downloadStart != nil {
            ProgressView()
          }
        }
      Text("Attachment", bundle: .module)
    }
    .padding(.horizontal, 4)
  }

  private func download(at index: Int) {
    downloadStart = .now
    page.openAttachment(at: index)
  }

  private var webPage: some View {
    SyllabusWebView(url: url, section: lecture.section, page: page) { event in
      switch event {
      case .opened: phase = .opened
      case .listed: phase = .listed
      case .closed: dismiss()
      case .failed(let message): phase = .failed(message: message)
      case .website(let text): website = Lecture.syllabusWebsite(in: text)
      case .attachments(let names): attachments = names
      case .downloaded(let file):
        downloadStart = nil
        attachment = file
      case .downloadFailed(let message):
        downloadStart = nil
        downloadError = message
      case .link(let url): link = url
      }
    }
    // Only the syllabus makes room for the bar.
    .ignoresSafeArea(edges: phase == .listed ? [] : .top)
    .background(.white)
    // The page lists every section on its way to the syllabus.
    .opacity(phase == .loading ? 0 : 1)
    .overlay {
      if phase == .loading {
        ProgressView()
      }
    }
    .task {
      try? await Task.sleep(for: Self.patience)
      if !Task.isCancelled, phase == .loading { phase = .listed }
    }
  }
}
