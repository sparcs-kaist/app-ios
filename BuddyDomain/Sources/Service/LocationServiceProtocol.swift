//
//  LocationServiceProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 01/01/2027.
//

import Foundation

public protocol LocationServiceProtocol: Sendable {
  /// Where the user is, and again whenever they have moved or changed what the app may know. Asks for
  /// permission if nobody has yet. Locating stops with the task that reads the stream.
  func updates() -> AsyncStream<UserLocation>
}
