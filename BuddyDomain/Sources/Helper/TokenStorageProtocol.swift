//
//  TokenStorageProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 05/10/2025.
//

import Foundation
import Combine

public protocol TokenStorageProtocol: Sendable {
  var tokenStatePublisher: AnyPublisher<TokenState?, Never> { get }
  var currentTokenState: TokenState? { get }

  func save(accessToken: String, refreshToken: String?) throws
  func getAccessToken() -> String?
  func getRefreshToken() -> String?
  func readRefreshToken() throws -> String?
  func isTokenExpired() -> Bool
  func getTokenExpirationDate() -> Date?
  func clearTokens()
}

public extension TokenStorageProtocol {
  /// Whether nobody is signed in. A keychain that can't be read, as before the first unlock, says
  /// nothing either way, so it doesn't count as signed out.
  var isSignedOut: Bool {
    guard getAccessToken() == nil, case .success(nil) = Result(catching: { try readRefreshToken() }) else {
      return false
    }
    return true
  }
}
