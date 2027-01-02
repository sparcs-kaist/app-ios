//
//  ChatArrivalBubble.swift
//  soap
//
//  Created by Soongyu Kwon on 18/07/2025.
//

import Foundation
import SwiftUI

struct ChatArrivalBubble: View {
  var body: some View {
    Text("Settlement isn't complete yet.\n\nTap the **+ button** at the bottom left, then **Request Settlement** or **Send Payment**.", bundle: .module)
      .padding(12)
      .background(Color.secondarySystemBackground, in: .rect(cornerRadius: 24))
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
//    TaxiArrivalBubble()
//  }
//  .padding()
//}
