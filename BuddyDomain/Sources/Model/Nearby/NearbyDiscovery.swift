//
//  NearbyDiscovery.swift
//  BuddyDomain
//

import Foundation

/// What a running nearby session reports each time something changes.
public struct NearbyDiscovery: Equatable, Sendable {
  /// The people around, in the order they first appeared.
  public var peers: [NearbyPeer]
  /// `false` while the relay can't be reached and nothing of ours is published
  /// on it, so nobody can find us and we can't look anyone up.
  public var isRelayAvailable: Bool

  public init(peers: [NearbyPeer], isRelayAvailable: Bool = true) {
    self.peers = peers
    self.isRelayAvailable = isRelayAvailable
  }
}
