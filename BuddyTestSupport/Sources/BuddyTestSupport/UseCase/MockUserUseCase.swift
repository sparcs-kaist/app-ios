//
//  MockUserUseCase.swift
//  BuddyTestSupport
//

import Foundation
import BuddyDomain

/// Keeps the Taxi user it last fetched from `taxiUserRepository`, as the real one does.
public final class MockUserUseCase: UserUseCaseProtocol, @unchecked Sendable {
  private let taxiUserRepository: TaxiUserRepositoryProtocol?

  /// Thrown by `fetchTaxiUser`, which then leaves `taxiUser` as it was.
  public var fetchTaxiUserError: Error?

  public var araUser: AraUser?
  public var taxiUser: TaxiUser?
  public var feedUser: FeedUser?
  public var otlUser: OTLUser?

  public init(taxiUserRepository: TaxiUserRepositoryProtocol? = nil) {
    self.taxiUserRepository = taxiUserRepository
  }

  public func fetchUsers() async { }
  public func fetchAraUser() async throws { }

  public func fetchTaxiUser() async throws {
    if let fetchTaxiUserError { throw fetchTaxiUserError }
    if let taxiUserRepository { taxiUser = try await taxiUserRepository.fetchUser() }
  }

  public func fetchFeedUser() async throws { }
  public func fetchOTLUser() async throws { }
  public func updateAraUser(params: [String: Any]) async throws { }
  public func updateInterestedDepartments(departmentIDs: [Int]) async throws { }
}
