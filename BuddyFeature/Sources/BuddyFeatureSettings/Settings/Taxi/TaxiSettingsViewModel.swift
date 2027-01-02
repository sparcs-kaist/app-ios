//
//  TaxiSettingsViewModel.swift
//  soap
//
//  Created by 하정우 on 8/29/25.
//

import Foundation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiSettingsViewModel")

@MainActor
protocol TaxiSettingsViewModelProtocol: Observable {
  var nickname: String { get set }
  var bankName: String? { get set }
  var bankNumber: String { get set }
  var phoneNumber: String { get set }
  var residence: String { get set }
  var showBadge: Bool { get set }
  var showAlert: Bool { get set }
  var alertContent: String { get set }
  var isSaving: Bool { get }
  var user: TaxiUser? { get }
  var state: TaxiSettingsViewModel.ViewState { get }

  func fetchUser() async
  /// Saves what changed. Returns false, with an alert naming what failed, unless all of it was saved.
  func editInformation() async -> Bool
}

@Observable
class TaxiSettingsViewModel: TaxiSettingsViewModelProtocol {
  enum ViewState: Equatable {
    case loading
    case loaded
    case error(message: LocalizedStringResource)
  }

  private enum Field {
    case bankAccount
    case phoneNumber
    case badge
    case nickname
    case residence

    /// Matches the field's label in the form.
    var title: String {
      switch self {
      case .bankAccount: String(localized: "Bank Account", bundle: .module)
      case .phoneNumber: String(localized: "Phone Number", bundle: .module)
      case .badge: String(localized: "Show Badge", bundle: .module)
      case .nickname: String(localized: "Nickname", bundle: .module)
      case .residence: String(localized: "Preferred Location", bundle: .module)
      }
    }
  }

  // MARK: - Dependencies
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  @ObservationIgnored @Injected(\.taxiUserRepository) private var taxiUserRepository: TaxiUserRepositoryProtocol?
  @ObservationIgnored @Injected(\.crashlyticsService) private var crashlyticsService: CrashlyticsServiceProtocol?

  // MARK: - Properties
  var nickname: String = ""
  var bankName: String?
  var bankNumber: String = ""
  var phoneNumber: String = ""
  var residence: String = ""
  var showBadge: Bool = false
  var showAlert: Bool = false
  var alertContent: String = ""
  private(set) var isSaving: Bool = false
  var user: TaxiUser?
  var state: ViewState = .loading

  // MARK: - Functions
  func fetchUser() async {
    guard let userUseCase else { return }

    state = .loading
    self.user = await userUseCase.taxiUser
    guard let user = self.user else {
      state = .error(message: "Taxi User Information Not Found.")
      return
    }
    nickname = user.nickname
    bankName = user.account.split(separator: " ").first.map { String($0) }
    bankNumber = String(user.account.split(separator: " ").last ?? "")
    phoneNumber = (user.phoneNumber ?? "").filter { $0.isASCIINumber }
    residence = user.residence ?? ""
    showBadge = user.badge ?? false
    state = .loaded
  }

  func editInformation() async -> Bool {
    guard !isSaving, let userUseCase, let taxiUserRepository else { return false }

    isSaving = true
    defer { isSaving = false }

    var failedFields: [Field] = []
    func save(_ field: Field, _ edit: () async throws -> Void) async {
      do {
        try await edit()
      } catch {
        logger.error("Failed to save \(String(describing: field), privacy: .public): \(error.localizedDescription, privacy: .public)")
        crashlyticsService?.recordException(error: error)
        failedFields.append(field)
      }
    }

    if let account = editedBankAccount {
      await save(.bankAccount) { try await taxiUserRepository.editBankAccount(account: account) }
    }
    if !phoneNumber.isEmpty && user?.phoneNumber != phoneNumber.formatPhoneNumber() {
      await save(.phoneNumber) {
        try await taxiUserRepository.registerPhoneNumber(phoneNumber: phoneNumber.formatPhoneNumber())
      }
    }
    // Only a registered number has a badge.
    if !phoneNumber.isEmpty, !failedFields.contains(.phoneNumber), user?.badge != showBadge {
      await save(.badge) { try await taxiUserRepository.editBadge(showBadge: showBadge) }
    }
    if user?.nickname != nickname {
      await save(.nickname) { try await taxiUserRepository.editNickname(nickname: nickname) }
    }
    if let residence = editedResidence {
      await save(.residence) {
        if residence.isEmpty {
          try await taxiUserRepository.deleteResidence()
        } else {
          try await taxiUserRepository.registerResidence(residence: residence)
        }
      }
    }

    // The edits stand even if this fails. What's typed stays, so a field that failed can be retried
    // without sending the saved ones again.
    do {
      try await userUseCase.fetchTaxiUser()
      user = await userUseCase.taxiUser
    } catch {
      logger.error("Failed to fetch user information: \(error.localizedDescription, privacy: .public)")
    }

    guard !failedFields.isEmpty else { return true }
    let fields = failedFields.map(\.title).formatted(.list(type: .and))
    alertContent = String(
      localized: "These changes couldn't be saved: \(fields). Check them and try again.",
      bundle: .module
    )
    showAlert = true
    return false
  }

  /// The account to save: empty to remove it, or nil if it hasn't changed or is half filled in.
  private var editedBankAccount: String? {
    let current = (user?.account ?? "").split(separator: " ")
    let currentAccount = if let name = current.first, let number = current.last { "\(name) \(number)" } else { "" }
    let account: String
    switch (bankName, bankNumber.isEmpty) {
    case (let bankName?, false): account = "\(bankName) \(bankNumber)"
    case (nil, true): account = ""
    default: return nil
    }
    return account == currentAccount ? nil : account
  }

  /// The residence to save: empty to remove it, or nil if it hasn't changed.
  private var editedResidence: String? {
    let trimmedResidence = residence.trimmingCharacters(in: .whitespacesAndNewlines)
    let currentResidence = (user?.residence ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return currentResidence == trimmedResidence ? nil : trimmedResidence
  }
}
