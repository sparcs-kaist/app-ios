//
//  CampusMapStyleSettingsView.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import BuddyDomain
import Factory
import FirebaseAnalytics

/// Chooses how the campus map is drawn, showing the map itself in each style, and whether it is
/// light or dark.
public struct CampusMapStyleSettingsView: View {
  @AppStorage(CampusMapStyle.storageKey) private var selection: CampusMapStyle = .standard
  @AppStorage(CampusMapAppearance.storageKey) private var appearance: CampusMapAppearance = .standard
  @State private var tiles: CampusMapTiles?
  @Injected(\.campusMapRepository) private var campusMapRepository: CampusMapRepositoryProtocol?

  public init() {}

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
          ForEach(CampusMapStyle.allCases) { style in
            option(style)
          }
        }

        VStack(alignment: .leading, spacing: 10) {
          Text("Appearance", bundle: .module)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
          Picker(String(localized: "Appearance", bundle: .module), selection: $appearance) {
            ForEach(CampusMapAppearance.allCases) { appearance in
              Text(appearance.title).tag(appearance)
            }
          }
          .pickerStyle(.segmented)
          .disabled(selection.isAlwaysDark)
          if selection.isAlwaysDark {
            Text("\(selection.title) is always dark.", bundle: .module)
              .font(.footnote)
              .foregroundStyle(.secondary)
          }
        }

        Text(verbatim: "© MapTiler © OpenMapTiles © OpenStreetMap contributors")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .padding()
      .contentWidth()
    }
    .background(Color(uiColor: .systemGroupedBackground))
    .navigationTitle(Text("Map Style", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .sensoryFeedback(.selection, trigger: selection)
    .sensoryFeedback(.selection, trigger: appearance)
    .task {
      guard tiles == nil else { return }
      // Without the tiles the styles can still be chosen by name.
      tiles = try? await campusMapRepository?.fetchTiles()
    }
    .analyticsScreen(name: "Map Style", class: String(describing: Self.self))
  }

  private func option(_ style: CampusMapStyle) -> some View {
    let isSelected = style == selection
    return Button {
      withAnimation(.smooth(duration: 0.2)) { selection = style }
    } label: {
      VStack(spacing: 10) {
        CampusMapStylePreview(style: style, tiles: tiles)
          .clipShape(.rect(cornerRadius: 18, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
              .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isSelected ? 3 : 1)
          }
        HStack(spacing: 6) {
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
            .contentTransition(.symbolEffect(.replace))
          Text(verbatim: style.title)
            .foregroundStyle(.primary)
        }
        .font(.subheadline.weight(isSelected ? .semibold : .regular))
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(style.title)
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }
}
