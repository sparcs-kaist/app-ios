//
//  TaxiRoom+Invitation.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

extension TaxiRoom {
  /// The message that goes with this group's link when it's shared.
  var invitation: Text {
    let route = "\(source.title.localized()) → \(destination.title.localized())"
    let departure = departAt.formatted(
      .dateTime.month().day().weekday(.abbreviated).hour().minute().inKorea
    )
    return Text("🚕 Join this taxi group\n\(route)\n\(departure)", bundle: .module)
  }
}
