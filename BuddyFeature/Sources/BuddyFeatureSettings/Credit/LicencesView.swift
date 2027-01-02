//
//  LicencesView.swift
//  BuddyFeatureSettings
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureMap
import FirebaseAnalytics

/// The licence of one piece of open-source work in the app.
private struct Licence: Identifiable {
  let url: URL

  var id: URL { url }
  var name: String { url.deletingPathExtension().lastPathComponent }

  /// Every text file in `folder`. To list another licence, add its file there.
  static func all(in folder: URL?) -> [Licence] {
    guard let folder,
          let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    else { return [] }
    return files
      .filter { $0.pathExtension == "txt" }
      .map(Licence.init)
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}

struct LicencesView: View {
  @State private var mapLicences: [Licence] = []
  @State private var packageLicences: [Licence] = []

  var body: some View {
    List {
      Section(header: Text("Map Data", bundle: .module)) {
        ForEach(CampusMapLicences.data) { source in
          Link(destination: source.url) {
            LabeledContent {
              Image(systemName: "arrow.up.right")
                .accessibilityHidden(true)
            } label: {
              Text(verbatim: "© \(source.name)")
                .foregroundStyle(Color.primary)
            }
          }
        }
      }
      Section(header: Text("Map Styles and Fonts", bundle: .module)) {
        rows(mapLicences)
      }
      Section(header: Text("Libraries", bundle: .module)) {
        rows(packageLicences)
      }
    }
    .navigationTitle(Text("Open-Source Licences", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      mapLicences = Licence.all(in: CampusMapLicences.folder)
      packageLicences = Licence.all(in: Bundle.module.url(forResource: "Licences", withExtension: nil))
    }
    .analyticsScreen(name: "Licences", class: String(describing: Self.self))
  }

  private func rows(_ licences: [Licence]) -> some View {
    ForEach(licences) { licence in
      NavigationLink(licence.name) {
        LicenceTextView(licence: licence)
      }
    }
  }
}

private struct LicenceTextView: View {
  let licence: Licence

  @State private var text: String = ""

  var body: some View {
    ScrollView {
      Text(verbatim: text)
        .font(.caption)
        .foregroundStyle(.secondary)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .contentWidth()
    }
    .navigationTitle(licence.name)
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      text = (try? String(contentsOf: licence.url, encoding: .utf8)) ?? ""
    }
  }
}

#Preview {
  NavigationStack {
    LicencesView()
  }
}
