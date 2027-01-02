//
//  TaxiChatViewModelProtocol.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 17/07/2025.
//

import Observation
import UIKit

@MainActor
public protocol TaxiChatViewModelProtocol: Observable {
  var state: TaxiChatViewState { get }
  var renderItems: [ChatRenderItem] { get }
  var taxiUser: TaxiUser? { get }
  var room: TaxiRoom { get }
  var isUploading: Bool { get }

  var scrollToBottomTrigger: Int { get }

  var alertState: AlertState? { get set }
  var isAlertPresented: Bool { get set }

  var isLeaveRoomAvailable: Bool { get }
  var isCommitSettlementAvailable: Bool { get }
  var isCommitPaymentAvailable: Bool { get }
  /// Whether you have a bank account saved for the others to pay into.
  var hasBankAccount: Bool { get }
  /// Whether you asked for the money but your bank account isn't in the chat.
  var isSendBankAccountAvailable: Bool { get }
  var isArrivalToggleEnabled: Bool { get }
  var isArrived: Bool { get set }
  var hasCarrier: Bool { get set }
  var arrivedCount: Int { get }
  var account: String? { get }
  /// Whether the bank account to pay into may be in older chats that haven't been loaded.
  var isAccountUnknown: Bool { get }
  var isLoadingOlderChats: Bool { get }
  /// Whether the last request for older chats failed; they're then loaded only when asked again.
  var hasOlderChatsFailed: Bool { get }

  func setup() async
  /// Marks this ride's chat as on screen, whose chats are read as they arrive.
  func enterChat()
  /// Marks this ride's chat as no longer on screen.
  func exitChat()

  /// Loads the chats before those shown, unless there are none, or the last attempt failed.
  func loadOlderChats() async
  func retryOlderChats() async
  func fetchInitialChats() async
  func sendChat(_ message: String, type: TaxiChat.ChatType)
  func leaveRoom() async throws
  func commitSettlement(settlementAmount: Int)
  func commitPayment()
  func refreshTaxiUser() async
  func sendBankAccount() async
  func updateArrival(isArrived: Bool)
  func updateCarrier(hasCarrier: Bool)
  func sendImage(_ image: UIImage) async throws
}
