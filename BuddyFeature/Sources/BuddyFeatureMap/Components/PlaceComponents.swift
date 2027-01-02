//
//  PlaceComponents.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import BuddyDomain
import Nuke
import NukeUI

/// The round, tinted category glyph Apple Maps puts beside every place.
struct PlaceIcon: View {
  let place: CampusPlace
  var size: CGFloat = 36

  var body: some View {
    symbol
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background(place.category.tint.gradient, in: .circle)
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var symbol: some View {
    if let text = place.iconText {
      Text(verbatim: text)
        .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, size * 0.1)
    } else {
      place.category.symbol
        .font(.system(size: size * 0.44, weight: .semibold))
    }
  }
}

/// "Open · Closes 19:00" with the status word coloured.
struct OpeningStatusText: View {
  let status: OpeningStatus

  var body: some View {
    if let detail = status.detail {
      Text("\(Text(status.title).foregroundStyle(status.tint).fontWeight(.medium)) · \(detail)", bundle: .module)
    } else {
      Text(status.title)
        .foregroundStyle(status.tint)
        .fontWeight(.medium)
    }
  }
}

/// A place in a list: icon, name, and a line of category, distance and opening status.
struct PlaceRow: View {
  let place: CampusPlace
  let viewModel: CampusMapViewModelProtocol
  var showsPin: Bool = true

  var body: some View {
    HStack(spacing: 12) {
      PlaceIcon(place: place, size: 40)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 4) {
          Text(place.displayNameWithCode)
            .font(.body.weight(.semibold))
            .lineLimit(1)
          if showsPin && viewModel.isPinned(place) {
            Image(systemName: "pin.fill")
              .font(.caption2)
              .foregroundStyle(.indigo)
              .accessibilityLabel(Text("Pinned", bundle: .module))
          }
        }

        HStack(spacing: 4) {
          Text(place.kindTitle)
          if let distance = viewModel.distance(to: place) {
            Text(verbatim: "·")
            Text(distance.distanceText)
          }
          TimelineView(.everyMinute) { context in
            if let status = viewModel.openingStatus(of: place, at: context.date) {
              HStack(spacing: 4) {
                Text(verbatim: "·")
                Text(status.title)
                  .foregroundStyle(status.tint)
              }
            }
          }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
      }

      Spacer(minLength: 0)
    }
    .contentShape(.rect)
  }
}

/// Stands in for a photo until the API serves real ones: a soft gradient keyed to the photo's hue,
/// with the category glyph so a row of them still reads as "this place".
struct PlacePhotoView: View {
  let photo: PlacePhoto
  let category: CampusPlaceCategory

  var body: some View {
    placeholder
      .overlay {
        if let url = photo.url, url.isFileURL, let image = UIImage(contentsOfFile: url.path) {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else if let url = photo.url {
          // No larger than it is ever drawn.
          LazyImage(request: ImageRequest(url: url, processors: [.resize(width: 160)])) { state in
            if let image = state.image {
              image.resizable().scaledToFill()
            }
          }
        } else {
          category.symbol
            .font(.system(size: 34, weight: .semibold))
            .foregroundStyle(.white.opacity(0.55))
        }
      }
      .clipped()
      .overlay(alignment: .bottomLeading) {
        if let caption = photo.caption {
          Text(caption)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(8)
        }
      }
      .accessibilityLabel(Text("Photo", bundle: .module))
  }

  /// Grey while a real photo loads; a tint for a mock one.
  @ViewBuilder
  private var placeholder: some View {
    if photo.url != nil {
      Rectangle().fill(.fill.tertiary)
    } else {
      LinearGradient(
        colors: [
          Color(hue: photo.hue, saturation: 0.45, brightness: 0.85),
          Color(hue: photo.hue, saturation: 0.65, brightness: 0.55)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
    }
  }
}

struct PlaceDetailSection<Content: View>: View {
  var title: String?
  var trailing: AnyView?
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let title {
        HStack {
          Text(title)
            .font(.title3.weight(.bold))
            .accessibilityAddTraits(.isHeader)
          Spacer()
          trailing
        }
      }
      content
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// A list section header in Apple Maps' style: bold title with an optional trailing link.
struct MapSectionHeader<Trailing: View>: View {
  let title: String
  @ViewBuilder var trailing: Trailing

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(title)
        .font(.title3.weight(.bold))
      Spacer()
      trailing
        .font(.subheadline)
    }
  }
}

extension MapSectionHeader where Trailing == EmptyView {
  init(title: String) {
    self.init(title: title) { EmptyView() }
  }
}
