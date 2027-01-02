//
//  TaxiChatViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 17/07/2025.
//

import SwiftUI
import Observation
import Factory
import BuddyDomain
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiChatViewModel")

@MainActor
@Observable
class TaxiChatViewModel: TaxiChatViewModelProtocol, ContentLoading {
  // MARK: - Properties
  var state: TaxiChatViewState = .loading
  var renderItems: [ChatRenderItem] = []
  var hasContent: Bool { !renderItems.isEmpty }
  var taxiUser: TaxiUser?
  var isUploading: Bool = false

  var scrollToBottomTrigger: Int = 0

  var alertState: AlertState? = nil
  var isAlertPresented: Bool = false
  
  var isArrived: Bool = false
  var hasCarrier: Bool = false

  /// The last change to the room waiting to be sent. Each reply carries the whole room, so changes
  /// of every kind go one after another: otherwise an older reply arriving last would put back
  /// what a newer change had already set.
  @ObservationIgnored private var roomUpdate: Task<Void, Never>?
  /// Your arrival and luggage changes still on their way; the generation is that of the latest
  /// change, the only one whose outcome the switch should show.
  @ObservationIgnored private var arrivalUpdate: Task<Void, Never>?
  @ObservationIgnored private var arrivalGeneration = 0
  @ObservationIgnored private var carrierUpdate: Task<Void, Never>?
  @ObservationIgnored private var carrierGeneration = 0

  private(set) var isLoadingOlderChats = false
  private(set) var hasOlderChatsFailed = false
  /// Whether there may be chats before those shown, until the server has none left.
  private var hasOlderChats = true
  private var accountChats: [TaxiChat] = []
  /// Who asked for the money, in the chats loaded so far.
  private var settlementAuthorIDs: Set<String> = []
  /// Whether you asked for the money just now, so no account can have been sent before.
  private var hasJustRequestedSettlement = false

  var room: TaxiRoom
  @ObservationIgnored private var observationTasks: [Task<Void, Never>] = []

  private let renderItemBuilder = ChatRenderItemBuilder(
    policy: TaxiGroupingPolicy(),
    positionResolver: ChatBubblePositionResolver(),
    presentationPolicy: DefaultMessagePresentationPolicy()
  )

  // MARK: - Dependencies
  @ObservationIgnored @Injected(
    \.taxiChatUseCase
  ) private var taxiChatUseCase: TaxiChatUseCaseProtocol?
  @ObservationIgnored @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  @ObservationIgnored @Injected(\.taxiRoomRepository) private var taxiRoomRepository: TaxiRoomRepositoryProtocol?
  @ObservationIgnored @Injected(\.taxiUnreadStore) private var taxiUnreadStore: TaxiUnreadStoreProtocol?
  /// The ride last entered, which is left even if the ride shown changes meanwhile.
  @ObservationIgnored private var enteredRoomID: String?

  // MARK: - Initialiser
  init(room: TaxiRoom) {
    self.room = room
  }

  // While the chat is on screen its chats are read as they arrive, so they neither count as
  // unread nor show as notifications.
  func enterChat() {
    enteredRoomID = room.id
    taxiUnreadStore?.enterRoom(room.id)
  }

  func exitChat() {
    guard let enteredRoomID else { return }
    taxiUnreadStore?.leaveRoom(enteredRoomID)
    self.enteredRoomID = nil
  }

  func setup() async {
    guard let taxiChatUseCase else { return }
    await fetchTaxiUser()

    await taxiChatUseCase.setRoom(self.room)

    await bind()
  }

  private func fetchTaxiUser() async {
    guard let userUseCase else { return }
    
    self.taxiUser = await userUseCase.taxiUser
  }

  private func bind() async {
    guard let taxiChatUseCase else { return }

    let chatStream = await taxiChatUseCase.chatStream()
    let roomUpdateStream = await taxiChatUseCase.roomUpdateStream()

    observationTasks.forEach { $0.cancel() }
    observationTasks = []

    observationTasks.append(Task { [weak self] in
      for await chats in chatStream {
        guard let self else { return }
        let filtered = chats.filter { $0.roomID == self.room.id }
        self.renderItems = self.renderItemBuilder.build(chats: filtered, myUserID: self.taxiUser?.oid)
        self.accountChats = filtered.filter { $0.type == .account }
        self.settlementAuthorIDs = Set(filtered.filter { $0.type == .settlement }.compactMap(\.authorID))
        // Chats in another of your rides say nothing about whether this one's have arrived.
        if chats.isEmpty || !filtered.isEmpty { self.state = .loaded }
        self.findAccount()
      }
    })

    observationTasks.append(Task { [weak self] in
      for await updatedRoom in roomUpdateStream {
        guard let self else { return }
        self.room = updatedRoom
        self.syncOwnStatus()
        self.findAccount()
      }
    })
  }

  deinit {
    observationTasks.forEach { $0.cancel() }
  }

  func loadOlderChats() async {
    guard let taxiChatUseCase, state == .loaded, hasContent,
          hasOlderChats, !isLoadingOlderChats, !hasOlderChatsFailed else { return }

    isLoadingOlderChats = true
    defer { isLoadingOlderChats = false }
    do {
      // On until the account turns up, if it may be further back.
      repeat {
        hasOlderChats = try await taxiChatUseCase.fetchOlderChats()
      } while isAccountUnknown
    } catch {
      hasOlderChatsFailed = true
    }
  }

  func retryOlderChats() async {
    hasOlderChatsFailed = false
    await loadOlderChats()
  }

  func fetchInitialChats() async {
    guard let taxiChatUseCase else { return }
    
    syncOwnStatus()

    // The chats themselves arrive in the chat stream, which sets `state` to `.loaded`.
    await load(
      failureTitle: String(localized: "Unable to Load Chats", bundle: .module),
      retry: { [weak self] in await self?.fetchInitialChats() }
    ) {
      try await taxiChatUseCase.fetchInitialChats()
    }
  }

  func sendChat(_ message: String, type: TaxiChat.ChatType) {
    guard let taxiChatUseCase else { return }

    if type == .text && message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }

    scrollToBottomTrigger += 1

    Task {
      do {
        try await taxiChatUseCase.sendChat(message, type: type)
      } catch {
        logger.error("Failed to send chat: \(error.localizedDescription, privacy: .public)")
        alertState = AlertState(title: String(localized: "Error", bundle: .module), message: error.localizedDescription)
        isAlertPresented = true
      }
    }
  }

  func leaveRoom() async throws {
    guard let taxiRoomRepository else { return }
    let _ = try await taxiRoomRepository.leaveRoom(id: room.id)
  }

  var isLeaveRoomAvailable: Bool {
    return !room.isDeparted
  }

  var isArrivalToggleEnabled: Bool {
    room.departAt > Date()
  }
  
  var arrivedCount: Int {
    room.participants.filter(\.isArrived).count
  }

  func commitSettlement(settlementAmount: Int) {
    guard let taxiRoomRepository else { return }

    enqueueRoomUpdate { [self] in
      do {
        let room: TaxiRoom = try await taxiRoomRepository.commitSettlement(
          id: self.room.id,
          settlementAmount: settlementAmount
        )
        hasJustRequestedSettlement = true
        self.room = room
      } catch {
        logger.error("Failed to commit settlement: \(error.localizedDescription, privacy: .public)")
        alertState = AlertState(title: String(localized: "Error", bundle: .module), message: error.localizedDescription)
        isAlertPresented = true
        return
      }
      // The request stands from here on, so a failure below is only about the account.
      await refreshTaxiUser()
      if hasBankAccount { await sendBankAccount() }
    }
  }

  var hasBankAccount: Bool {
    taxiUser?.account.isEmpty == false
  }

  /// Once you have asked for the money, until your account is in the chat.
  var isSendBankAccountAvailable: Bool {
    guard (room.settlementTotal ?? 0) > 0, !isAccountUnknown,
          let me = currentParticipant, me.isSettlement == .requestedSettlement else { return false }
    return !accountChats.contains { $0.authorID == me.id }
  }

  /// Reads your details again, as the account may have been added in Settings since.
  func refreshTaxiUser() async {
    guard let user = await userUseCase?.taxiUser else { return }
    taxiUser = user
  }

  func sendBankAccount() async {
    guard let taxiChatUseCase else { return }
    await refreshTaxiUser()

    guard let account = taxiUser?.account, !account.isEmpty else {
      alertState = AlertState(
        title: String(localized: "No Bank Account", bundle: .module),
        message: String(localized: "Add your bank account in Settings, under Taxi, then send it from the + button here.", bundle: .module)
      )
      isAlertPresented = true
      return
    }

    do {
      try await taxiChatUseCase.sendChat(account, type: .account)
    } catch {
      logger.error("Failed to send bank account: \(error.localizedDescription, privacy: .public)")
      alertState = AlertState(
        title: String(localized: "Unable to Send Your Bank Account", bundle: .module),
        message: error.localizedDescription,
        retry: { [weak self] in await self?.sendBankAccount() }
      )
      isAlertPresented = true
    }
  }

  var isCommitSettlementAvailable: Bool {
    return room.isDeparted && room.settlementTotal == 0
  }

  func commitPayment() {
    guard let taxiRoomRepository else { return }

    enqueueRoomUpdate { [self] in
      do {
        let room: TaxiRoom = try await taxiRoomRepository.commitPayment(id: self.room.id)
        self.room = room
      } catch {
        logger.error("Failed to commit payment: \(error.localizedDescription, privacy: .public)")
        alertState = AlertState(title: String(localized: "Error", bundle: .module), message: error.localizedDescription)
        isAlertPresented = true
      }
    }
  }

  var isCommitPaymentAvailable: Bool {
    guard room.isDeparted,
          (room.settlementTotal ?? 0) > 0,
          let me = room.participants.first(where: { $0.id == taxiUser?.oid })
    else { return false }

    return me.isSettlement == .paymentRequired
  }

  /// Your arrival and luggage as the room last came from the server, unless a change of yours is
  /// still on its way, which the switch already shows.
  private func syncOwnStatus() {
    if arrivalUpdate == nil {
      isArrived = currentParticipant?.isArrived ?? false
    }
    if carrierUpdate == nil {
      hasCarrier = currentParticipant?.hasCarrier ?? false
    }
  }

  /// Shows the change straight away, and puts back the server's state if it refuses it, so the
  /// switch never claims a state the other riders cannot see.
  func updateArrival(isArrived: Bool) {
    guard let taxiRoomRepository else { return }

    self.isArrived = isArrived
    arrivalGeneration += 1
    let generation = arrivalGeneration
    arrivalUpdate = enqueueRoomUpdate { [self] in
      do {
        room = try await taxiRoomRepository.updateArrival(id: room.id, isArrived: isArrived)
      } catch {
        logger.error("Failed to update arrival: \(error.localizedDescription, privacy: .public)")
        alertState = AlertState(title: String(localized: "Error", bundle: .module), message: error.localizedDescription)
        isAlertPresented = true
      }
      if generation == arrivalGeneration {
        arrivalUpdate = nil
        syncOwnStatus()
      }
    }
  }

  /// Shows the change straight away, and puts back the server's state if it refuses it.
  func updateCarrier(hasCarrier: Bool) {
    guard let taxiRoomRepository else { return }

    self.hasCarrier = hasCarrier
    carrierGeneration += 1
    let generation = carrierGeneration
    carrierUpdate = enqueueRoomUpdate { [self] in
      do {
        room = try await taxiRoomRepository.updateCarrier(id: room.id, hasCarrier: hasCarrier)
      } catch {
        logger.error("Failed to update carrier: \(error.localizedDescription, privacy: .public)")
        alertState = AlertState(title: String(localized: "Error", bundle: .module), message: error.localizedDescription)
        isAlertPresented = true
      }
      if generation == carrierGeneration {
        carrierUpdate = nil
        syncOwnStatus()
      }
    }
  }

  /// Sends a change to the room once every change before it has had its reply.
  @discardableResult
  private func enqueueRoomUpdate(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
    let previous = roomUpdate
    let update = Task {
      await previous?.value
      await operation()
    }
    roomUpdate = update
    return update
  }

  var account: String? {
    guard let payer else { return nil }
    return accountChats.last(where: { $0.authorID == payer.id })?.content
  }

  /// A chat opens at its latest messages, so the account may be further back. It is sent after the
  /// settlement it goes with, so once that is loaded there is nothing more to look for.
  var isAccountUnknown: Bool {
    guard let payer, hasOlderChats, !hasJustRequestedSettlement else { return false }
    return account == nil && !settlementAuthorIDs.contains(payer.id)
  }

  /// Loads older chats until the account turns up, if it may be among them.
  private func findAccount() {
    guard isAccountUnknown else { return }
    Task { [weak self] in await self?.loadOlderChats() }
  }

  /// Whoever paid for the taxi and asked for the money.
  private var payer: TaxiParticipant? {
    room.participants.first { $0.isSettlement == .requestedSettlement }
  }

  func sendImage(_ image: UIImage) async throws {
    guard let taxiChatUseCase else { return }

    scrollToBottomTrigger += 1

    isUploading = true
    defer { isUploading = false }

    try await taxiChatUseCase.sendImage(image)
  }

  private var currentParticipant: TaxiParticipant? {
    room.participants.first(where: { $0.id == taxiUser?.oid })
  }
}
