//
//  TaxiRoomRoutePicker.swift
//  BuddyFeatureTaxi
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import SwiftUI
import BuddyDomain
import BuddyFeatureMap

/// The new room's ends, and under them a map of where it goes.
struct TaxiRoomRoutePicker: View {
  @Binding var source: TaxiLocation?
  @Binding var destination: TaxiLocation?
  let locations: [TaxiLocation]
  let findRoute: (_ source: TaxiLocation, _ destination: TaxiLocation) async -> CampusRoute?

  private struct Ends: Equatable {
    let source: TaxiLocation?
    let destination: TaxiLocation?
  }

  /// The last route found, with its ends: they can have changed since.
  @State private var found: (ends: Ends, route: CampusRoute?)?

  private var ends: Ends { Ends(source: source, destination: destination) }

  var body: some View {
    VStack(spacing: 12) {
      TaxiDestinationPicker(source: $source, destination: $destination, locations: locations)

      CampusRideMap(
        source: source.map(stop),
        destination: destination.map(stop),
        route: found?.ends == ends ? found?.route : nil,
        // Room above for the markers, which rise above their coordinates, and below for their names.
        insets: EdgeInsets(top: 50, leading: 12, bottom: 24, trailing: 12),
        creditsInsets: EdgeInsets(top: 0, leading: 8, bottom: 8, trailing: 8)
      )
      .frame(height: 210)
      .background(.quinary)
      .clipShape(.rect(cornerRadius: 16))
      // The form scrolls from here too.
      .allowsHitTesting(false)
    }
    .padding(.bottom, 4)
    .task(id: ends) {
      guard let source, let destination else { return }
      let ends = ends
      let route = await findRoute(source, destination)
      if !Task.isCancelled { found = (ends, route) }
    }
  }

  private func stop(_ location: TaxiLocation) -> CampusRideMap.Stop {
    .init(name: location.title.localized(), point: location.point)
  }
}
