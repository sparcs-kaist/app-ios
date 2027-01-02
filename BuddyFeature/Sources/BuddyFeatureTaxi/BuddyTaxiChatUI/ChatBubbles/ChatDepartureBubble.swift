//
//  ChatDepartureBubble.swift
//  soap
//
//  Created by Soongyu Kwon on 18/07/2025.
//

import Foundation
import SwiftUI
import BuddyDomain

struct ChatDepartureBubble: View {
  let room: TaxiRoom

  @Environment(\.openURL) private var openURL
  @State private var showAlert: Bool = false

  var body: some View {
    VStack(alignment: .leading) {
      Text("⏰ Your taxi leaves in 15 minutes. Once everyone has gathered, call the taxi.", bundle: .module)
      
      if let emojiIdentifier = room.emojiIdentifier {
        VStack(alignment: .center) {
          Text("Group Identifier", bundle: .module)
            .fontWeight(.bold)
            .font(.headline)
          Text(emojiIdentifier.emoji)
            .font(.largeTitle)
          Text("Check the group identifier.", bundle: .module)
            .font(.caption)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
          RoundedRectangle(cornerRadius: 8)
            .fill(.background)
        )
      }

      Button(action: {
        showAlert = true
      }, label: {
        // Icon and title side by side, centred together: a `Label` stretched to the full width
        // pins its icon to the far edge and leaves the title off-centre.
        HStack(spacing: 6) {
          Image(systemName: "car.fill")
          Text("Call Taxi", bundle: .module)
        }
        .frame(maxWidth: .infinity)
      })
      .fontWeight(.medium)
      .buttonStyle(.glassProminent)
    }
    .frame(maxWidth: ChatBubbleMetrics.maxActionBubbleWidth)
    .padding(12)
    .background(Color.secondarySystemBackground, in: .rect(cornerRadius: 24))
    .alert(
      String(localized: "Call Taxi", bundle: .module),
      isPresented: $showAlert,
      actions: {
        Button(String(localized: "Open Kakao T", bundle: .module), role: .confirm) {
          if let url = TaxiDeepLinkHelper.kakaoTURL(source: room.source, destination: room.destination) {
            openURL(url)
          }
        }
        Button(String(localized: "Open Uber", bundle: .module), role: .confirm) {
          if let url = TaxiDeepLinkHelper.uberURL(source: room.source, destination: room.destination) {
            openURL(url)
          }
        }
        Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
      },
      message: {
        Text(
          String(localized: "The taxi app opens with your route from \(room.source.title.localized()) to \(room.destination.title.localized()) already set. Call the taxi once everyone has gathered.", bundle: .module)
        )
      }
    )
  }
}

//#Preview {
//  TaxiChatUserWrapper(
//    authorID: nil,
//    authorName: nil,
//    authorProfileImageURL: nil,
//    date: Date(),
//    isMe: false,
//    isGeneral: false,
//    isWithdrawn: false,
//    badge: true
//  ) {
//    TaxiDepartureBubble(room: TaxiRoom.mock)
//  }
//  .padding()
//}
//
