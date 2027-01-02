//
//  MainViewModel.swift
//  soap
//
//  Created by Soongyu Kwon on 09/02/2026.
//

import Foundation
import Observation
import Factory
import BuddyDomain

@MainActor
@Observable
final class MainViewModel {
  var invitedRoom: TaxiRoom? = nil
  /// A Taxi room whose chat to open, such as from a chat notification.
  var openedChatRoom: TaxiRoom? = nil
  var deepLinkedPost: AraPost? = nil
  /// The comment to show on the Ara post being opened, such as from a comment notification.
  var araCommentTarget: CommentTarget<Int>? = nil
  var alertState: AlertState? = nil
  var isAlertPresented: Bool = false
  /// Why a linked Ara post couldn't be opened. The Boards tab reports it, over any screen it has open.
  private(set) var postAlertState: AlertState? = nil
  var isPostAlertPresented: Bool = false

  @ObservationIgnored @Injected(
    \.taxiRoomRepository
  ) private var taxiRoomRepository: TaxiRoomRepositoryProtocol?
  @ObservationIgnored @Injected(
    \.araBoardUseCase
  ) private var araBoardUseCase: AraBoardUseCaseProtocol?
  @ObservationIgnored @Injected(
    \.taxiUnreadStore
  ) private var taxiUnreadStore: TaxiUnreadStoreProtocol?

  /// Unread Taxi chats, for the Taxi tab's badge.
  var taxiUnreadCount: Int { taxiUnreadStore?.totalCount ?? 0 }

  func resolveInvite(code: String) async {
    guard let taxiRoomRepository else { return }

    do {
      invitedRoom = try await taxiRoomRepository.getPublicRoom(id: code)
    } catch {
      alertState = .init(
        title: String(localized: "Invalid Invitation"),
        message: String(localized: "The link you followed is invalid. Please try again.")
      )
      isAlertPresented = true
    }
  }

  func resolveTaxiChat(roomID: String) async {
    guard let taxiRoomRepository else { return }

    do {
      openedChatRoom = try await taxiRoomRepository.getRoom(id: roomID)
    } catch {
      alertState = .init(
        title: String(localized: "Chat Not Found"),
        message: String(localized: "This ride's chat could not be opened. You may have left the ride.")
      )
      isAlertPresented = true
    }
  }

    func resolvePost(id: Int, commentID: Int? = nil) async {
    guard let araBoardUseCase else { return }

    // Before the post arrives, as it may be open already and refreshing by itself.
    araCommentTarget = CommentTarget(postID: id, commentID: commentID)

    do {
      deepLinkedPost = try await araBoardUseCase.fetchPost(origin: nil, postID: id)
    } catch {
      araCommentTarget = nil
      postAlertState = .init(
        title: String(localized: "Post Not Found"),
        message: String(localized: "The post you are looking for could not be found.")
      )
      isPostAlertPresented = true
    }
  }
}

