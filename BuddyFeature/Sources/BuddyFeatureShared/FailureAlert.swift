//
//  FailureAlert.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

public extension View {
  /// Says what went wrong over content that stays on screen, offering to try again if `alertState`
  /// has a way to.
  func failureAlert(_ alertState: AlertState?, isPresented: Binding<Bool>) -> some View {
    alert(
      alertState?.title ?? String(localized: "Error", bundle: .module),
      isPresented: isPresented,
      presenting: alertState
    ) { alertState in
      if let retry = alertState.retry {
        Button(String(localized: "Try Again", bundle: .module)) {
          Task { await retry() }
        }
        Button(String(localized: "Cancel", bundle: .module), role: .cancel) { }
      } else {
        Button(String(localized: "Okay", bundle: .module), role: .close) { }
      }
    } message: { alertState in
      Text(alertState.message)
    }
  }
}
