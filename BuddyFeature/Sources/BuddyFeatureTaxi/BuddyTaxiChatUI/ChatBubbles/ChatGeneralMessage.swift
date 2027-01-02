//
//  ChatGeneralMessage.swift
//  soap
//
//  Created by Soongyu Kwon on 18/07/2025.
//

import SwiftUI
import BuddyDomain

struct ChatGeneralMessage: View {
  let authorName: String?
  let type: TaxiChat.ChatType

  var body: some View {
    HStack {
      Spacer()

      switch type {
      case .entrance:
        Text("\(authorName ?? String(localized: "Unknown", bundle: .module)) has joined", bundle: .module)
      case .exit:
        Text("\(authorName ?? String(localized: "Unknown", bundle: .module)) has left", bundle: .module)
      default:
        EmptyView()
      }

      Spacer()
    }
    .foregroundStyle(.secondary)
    .fontWeight(.medium)
    .font(.footnote)
  }
}
