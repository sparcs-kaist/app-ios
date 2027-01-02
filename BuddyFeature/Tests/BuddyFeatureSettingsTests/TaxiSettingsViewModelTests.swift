import Foundation
import Testing
import Factory
import BuddyDomain
import BuddyTestSupport
@testable import BuddyFeatureSettings

@MainActor
@Suite("Taxi settings", .serialized)
struct TaxiSettingsViewModelTests {
  /// Loads the settings of a user with an account, a number, a badge and a residence.
  private func loadedViewModel(
    _ body: (TaxiSettingsViewModel, MockTaxiUserRepository, MockUserUseCase) async -> Void
  ) async throws {
    let repository = MockTaxiUserRepository(user: TaxiUser(
      id: "id", oid: "oid", name: "Alice Kim", nickname: "Alice", phoneNumber: "010-1234-5678",
      residence: "본원", email: "", withdraw: false, badge: true, ban: false,
      agreeOnTermsOfService: true, joinedAt: .distantPast, profileImageURL: nil,
      account: "카카오뱅크 3333011234567"
    ))
    let userUseCase = MockUserUseCase(taxiUserRepository: repository)
    try await userUseCase.fetchTaxiUser()
    Container.shared.taxiUserRepository.register { repository }
    Container.shared.userUseCase.register { userUseCase }
    Container.shared.crashlyticsService.register { MockCrashlyticsService() }
    defer {
      Container.shared.taxiUserRepository.reset()
      Container.shared.userUseCase.reset()
      Container.shared.crashlyticsService.reset()
    }

    let viewModel = TaxiSettingsViewModel()
    await viewModel.fetchUser()
    await body(viewModel, repository, userUseCase)
  }

  @Test func sendsOnlyWhatChanged() async throws {
    try await loadedViewModel { viewModel, repository, _ in
      viewModel.nickname = "Alice2"
      #expect(await viewModel.editInformation())
      #expect(repository.sentEdits == [.nickname])
      #expect(viewModel.user?.nickname == "Alice2")
      #expect(!viewModel.showAlert)
      #expect(!viewModel.isSaving)
    }
  }

  @Test func clearingTheBankAccountRemovesIt() async throws {
    try await loadedViewModel { viewModel, repository, _ in
      viewModel.bankName = nil
      viewModel.bankNumber = ""
      #expect(await viewModel.editInformation())
      #expect(repository.sentAccounts == [""])
      #expect(viewModel.user?.account == "")
    }
  }

  @Test func changesTheBankAccount() async throws {
    try await loadedViewModel { viewModel, repository, _ in
      viewModel.bankNumber = "1234567890"
      #expect(await viewModel.editInformation())
      #expect(repository.sentAccounts == ["카카오뱅크 1234567890"])
    }
  }

  @Test func aFailureIsReportedAndOnlyThatFieldIsRetried() async throws {
    try await loadedViewModel { viewModel, repository, _ in
      viewModel.nickname = "Alice2"
      viewModel.residence = "문지"
      repository.failingEdits = [.residence]
      #expect(await !viewModel.editInformation())
      #expect(viewModel.showAlert)
      #expect(!viewModel.alertContent.isEmpty)
      #expect(viewModel.state == .loaded)
      #expect(viewModel.residence == "문지")
      #expect(repository.sentEdits == [.nickname, .residence])

      repository.failingEdits = []
      #expect(await viewModel.editInformation())
      #expect(repository.sentEdits == [.nickname, .residence, .residence])
    }
  }

  @Test func savedEditsStandWhenReloadingTheUserFails() async throws {
    try await loadedViewModel { viewModel, _, userUseCase in
      viewModel.nickname = "Alice2"
      userUseCase.fetchTaxiUserError = TestError.testFailure
      #expect(await viewModel.editInformation())
      #expect(viewModel.state == .loaded)
      #expect(!viewModel.showAlert)
    }
  }
}
