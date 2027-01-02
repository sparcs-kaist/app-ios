//
//  MockTaxiUserRepository.swift
//  BuddyTestSupport
//

import Foundation
import BuddyDomain

/// Applies each edit to `user`, as the server would, unless its name is in `failingEdits`.
public final class MockTaxiUserRepository: TaxiUserRepositoryProtocol, @unchecked Sendable {
  public enum Edit: Hashable, Sendable {
    case bankAccount
    case phoneNumber
    case badge
    case nickname
    case residence
  }

  public var user: TaxiUser
  public var failingEdits: Set<Edit> = []

  /// The edits sent, in order, with the values they carried.
  public private(set) var sentEdits: [Edit] = []
  public private(set) var sentAccounts: [String] = []

  public init(user: TaxiUser) {
    self.user = user
  }

  public func bootstrap(ssoInfo: String) async throws { }

  public func fetchUser() async throws -> TaxiUser { user }

  public func editBankAccount(account: String) async throws {
    sentAccounts.append(account)
    try record(.bankAccount)
    update(account: account)
  }

  public func registerPhoneNumber(phoneNumber: String) async throws {
    try record(.phoneNumber)
    update(phoneNumber: phoneNumber, badge: true)
  }

  public func editBadge(showBadge: Bool) async throws {
    try record(.badge)
    update(badge: showBadge)
  }

  public func editNickname(nickname: String) async throws {
    try record(.nickname)
    update(nickname: nickname)
  }

  public func registerResidence(residence: String) async throws {
    try record(.residence)
    update(residence: residence)
  }

  public func deleteResidence() async throws {
    try record(.residence)
    update(residence: "")
  }

  public func fetchFavoriteRoutes() async throws -> [TaxiFavoriteRoute] { [] }

  public func createFavoriteRoute(sourceID: String, destinationID: String) async throws -> TaxiFavoriteRoute {
    throw TestError.notConfigured
  }

  public func deleteFavoriteRoute(id: String) async throws { }

  private func record(_ edit: Edit) throws {
    sentEdits.append(edit)
    if failingEdits.contains(edit) { throw TestError.testFailure }
  }

  private func update(
    nickname: String? = nil,
    phoneNumber: String? = nil,
    residence: String? = nil,
    badge: Bool? = nil,
    account: String? = nil
  ) {
    user = TaxiUser(
      id: user.id,
      oid: user.oid,
      name: user.name,
      nickname: nickname ?? user.nickname,
      phoneNumber: phoneNumber ?? user.phoneNumber,
      residence: residence ?? user.residence,
      email: user.email,
      withdraw: user.withdraw,
      badge: badge ?? user.badge,
      ban: user.ban,
      agreeOnTermsOfService: user.agreeOnTermsOfService,
      joinedAt: user.joinedAt,
      profileImageURL: user.profileImageURL,
      account: account ?? user.account
    )
  }
}
