//
//  soapApp.swift
//  soap
//
//  Created by Soongyu Kwon on 28/10/2024.
//

import SwiftUI
import Combine
import os
import FirebaseCore
import FirebaseMessaging
import UserNotifications
import Intents
import Factory
import BuddyDomain
import BuddyDataCore
import AppIntents
import FirebaseAnalytics
import SwiftData
import ChannelIOFront
import FirebaseCrashlytics
import BuddyFeatureShared

let logger = Logger(subsystem: "org.sparcs.soap", category: "App")

// MARK: - Main-actor AppDelegate (no MessagingDelegate here)
class AppDelegate: NSObject, UIApplicationDelegate {
  // Keep a strong reference so it doesn't deallocate
  private let pushDelegate = PushDelegate()
  private var signInObservation: AnyCancellable?
  private var permissionObservation: AnyCancellable?
  private let supportChat = SupportChat()
  @Injected(\.authUseCase) private var authUseCase: AuthUseCaseProtocol?
  @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil
  ) -> Bool {
    FirebaseApp.configure()

    // Taxi notifications are localized by the notification service extension, which cannot see
    // the language chosen for Buddy alone in Settings, so it is shared through the app group.
    UserDefaults(suiteName: "group.org.sparcs.soap")?
      .set(Bundle.main.preferredLocalizations.first, forKey: "appLanguage")

    // Firebase Crashlytics, for release builds only. Set either way, as Crashlytics remembers the
    // last value across launches and updates.
    #if DEBUG
    Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(false)
    #else
    Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(true)
    #endif

    Analytics.setAnalyticsCollectionEnabled(true)

    let center = UNUserNotificationCenter.current()
    center.delegate = pushDelegate
    center.setNotificationCategories([TaxiNotification.category])
    // Asked for once signed in, when it's clear what Buddy would send. The system asks only once,
    // so this does nothing on later launches.
    permissionObservation = authUseCase?.isAuthenticatedPublisher
      // The value is sent from the auth actor, and the closures below are main-actor isolated.
      .receive(on: DispatchQueue.main)
      .filter { $0 }
      .first()
      .sink { _ in
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
          logger.info("Notification permission granted: \(granted)")
        }
      }

    UIApplication.shared.registerForRemoteNotifications()

    ChannelIO.initialize(application)

    // FCM
    Messaging.messaging().delegate = pushDelegate
    // Signing out unregisters this device, and no new token arrives on signing back in, so the
    // current one is registered then. At launch the delegate above registers it.
    // Received on main first, as the closures below are main-actor isolated and the value is sent
    // from the auth actor.
    signInObservation = authUseCase?.isAuthenticatedPublisher
      .receive(on: DispatchQueue.main)
      .removeDuplicates()
      .dropFirst()
      .sink { [pushDelegate, supportChat] isAuthenticated in
        if isAuthenticated {
          pushDelegate.registerCurrentToken()
          supportChat.startAfterSignIn()
        } else {
          supportChat.stop()
          Messaging.messaging().deleteToken { error in
            if let error {
              logger.error("Failed to delete fcm token after signing out: \(error.localizedDescription, privacy: .public)")
            }
          }
        }
      }

    // Refresh token and fetch users
    Task {
      try? await authUseCase?.refreshAccessToken(force: true)
      await userUseCase?.fetchUsers()
      supportChat.startAtLaunch()
    }

    return true
  }

  // APNs device token → FCM
  func application(_ application: UIApplication,
                   didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Messaging.messaging().apnsToken = deviceToken
  }
}

// MARK: - Support chat
/// The ChannelTalk support chat, which belongs to whoever is signed in.
@MainActor
final class SupportChat {
  @Injected(\.authUseCase) private var authUseCase: AuthUseCaseProtocol?
  @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?
  private var startTask: Task<Void, Never>?

  /// Call once the users have been fetched. Does nothing when signed out, or when signing in has
  /// already started it.
  func startAtLaunch() {
    guard startTask == nil, authUseCase?.isAuthenticated == true else { return }
    startTask = Task {
      await boot(taxiUser: userUseCase?.taxiUser, memberID: userUseCase?.feedUser?.id)
    }
  }

  /// Fetches the new account's details first, as the stored ones are still the previous account's.
  /// If that fails the chat starts without them, rather than under someone else's name.
  func startAfterSignIn() {
    startTask?.cancel()
    startTask = Task {
      do {
        try await userUseCase?.fetchTaxiUser()
        try await userUseCase?.fetchFeedUser()
        await boot(taxiUser: userUseCase?.taxiUser, memberID: userUseCase?.feedUser?.id)
      } catch {
        logger.error("Failed to fetch users for the support chat: \(error.localizedDescription, privacy: .public)")
        boot(taxiUser: nil, memberID: nil)
      }
    }
  }

  func stop() {
    startTask?.cancel()
    startTask = nil
    ChannelIO.shutdown()
  }

  private func boot(taxiUser: TaxiUser?, memberID: String?) {
    // Signed out, or signed in again, while the users were being fetched.
    guard !Task.isCancelled else { return }

    let profile = CHTProfile()
      .set(name: taxiUser?.name ?? "Unknown")
      .set(email: taxiUser?.email ?? "Unknown")
      .set(mobileNumber: taxiUser?.phoneNumber ?? "Unknown")

    let bootConfig = CHTBootConfig(
      pluginKey: "b817c62b-ceb6-42a2-9781-d335b96f576f",
      memberId: memberID,
      memberHash: nil,
      profile: profile,
      channelButtonOption: nil,
      hidePopup: false,
      trackDefaultEvent: true,
      language: .device
    )

    ChannelIO.boot(with: bootConfig)
    ChannelIO.hideChannelButton()
  }
}

// MARK: - Non-actor-isolated delegate sink
final class PushDelegate: NSObject, UNUserNotificationCenterDelegate, MessagingDelegate {
  @Injected(\.fcmUseCase) private var fcmUseCase: FCMUseCaseProtocol?
  
  @Injected(\.taxiQuickReplyUseCase) private var taxiQuickReplyUseCase: TaxiQuickReplyUseCaseProtocol?

  // Foreground presentation. The system calls these delegate methods on the main thread, and
  // UIKit expects their completion handlers to be called there too: an async variant runs off it
  // and crashes the app when the notification is handled.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let content = notification.request.content
    if InboxPush.isInboxPush(content) {
      // A new entry in the Feed tab's list. The app badge is Taxi's alone.
      MainActor.assumeIsolated {
        let store = Container.shared.notificationInboxStore()
        Task { await store?.refresh() }
      }
      completionHandler([.banner, .list, .sound])
      return
    }
    guard let roomID = TaxiNotification.roomID(of: content) else {
      completionHandler([.banner, .badge, .sound])
      return
    }
    // The open chat already shows the message, and while the app is open the unread store keeps
    // the app badge, so a Taxi push changes neither.
    let activeRoomID = MainActor.assumeIsolated { Container.shared.taxiUnreadStore()?.activeRoomID }
    completionHandler(activeRoomID == roomID ? [] : [.banner, .list, .sound])
  }

  // Taps and actions on notifications
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let content = response.notification.request.content
    if InboxPush.isInboxPush(content) {
      if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
        let data = InboxPush.data(of: content)
        MainActor.assumeIsolated {
          InboxPush.open(data)
        }
      }
      completionHandler()
      return
    }
    guard let roomID = TaxiNotification.roomID(of: content) else {
      completionHandler()
      return
    }

    switch response.actionIdentifier {
    case TaxiNotification.replyActionIdentifier:
      guard let text = (response as? UNTextInputNotificationResponse)?.userText else {
        completionHandler()
        return
      }
      let roomName = content.userInfo["room_name"] as? String ?? content.title
      let useCase = taxiQuickReplyUseCase
      // Called here on the main thread and in the task on the main actor, so never concurrently.
      nonisolated(unsafe) let completionHandler = completionHandler
      MainActor.assumeIsolated {
        Task { @MainActor in
          await Self.reply(text, roomID: roomID, roomName: roomName, using: useCase)
          completionHandler()
        }
      }
    case UNNotificationDefaultActionIdentifier:
      MainActor.assumeIsolated {
        PendingDeepLink.post(.taxiChat(roomID: roomID))
      }
      completionHandler()
    default:
      completionHandler()
    }
  }

  /// Sends a reply typed into a Taxi notification. The system keeps the app running until the
  /// completion handler is called, even when the reply launched it in the background.
  @MainActor
  private static func reply(
    _ text: String,
    roomID: String,
    roomName: String,
    using useCase: TaxiQuickReplyUseCaseProtocol?
  ) async {
    do {
      try await useCase?.reply(text, roomID: roomID)
      Container.shared.taxiUnreadStore()?.markRead(roomID)
    } catch {
      logger.error("Failed to send a quick reply: \(error.localizedDescription, privacy: .public)")
      // Without this the reply would vanish silently; the notification keeps the reply action, so
      // it can be sent again.
      let failure = UNMutableNotificationContent()
      failure.title = roomName
      failure.body = String(localized: "Your reply couldn’t be sent. Tap Reply to try again.")
      failure.threadIdentifier = roomID
      failure.categoryIdentifier = TaxiNotification.categoryIdentifier
      failure.userInfo = ["category": "taxi_chat", "room_id": roomID, "room_name": roomName]
      // One per room, so failing again replaces it rather than adding another.
      try? await UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: "taxi_reply_failed.\(roomID)", content: failure, trigger: nil)
      )
    }
  }

  /// Registers this device's current token, such as after signing in, when no new token arrives.
  @MainActor
  func registerCurrentToken() {
    Task { @MainActor [fcmUseCase] in
      do {
        let fcmToken = try await Messaging.messaging().token()
        try await fcmUseCase?.register(fcmToken: fcmToken)
      } catch {
        logger.error("Failed to register fcm token after signing in: \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  // FCM token updates
  // Mark nonisolated explicitly to avoid accidental main-actor capture
  nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
    logger.debug("FCM token: \(String(describing: fcmToken))")
    // If you need to touch @MainActor state or UI:
    Task { @MainActor [fcmUseCase] in
      // save to Keychain / send to server / update view model
      guard let fcmToken else { return }
      
      do {
        try await fcmUseCase?.register(fcmToken: fcmToken)
      } catch {
        logger.error("Failed to register fcm token: \(error.localizedDescription, privacy: .public)")
      }
    }
  }
}

@main
struct soapApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
  @Injected(\.sessionBridgeService) private var sessionBridgeService: SessionBridgeServiceProtocol?

  init() {
    // watchOS support
    if let sessionBridgeService {
      sessionBridgeService.start()
    }

    // App Intents
    BuddyShortcuts.updateAppShortcutParameters()

    // SwiftData – timetable cache
    TimetableCacheContainer.shared = try? TimetableCacheContainer.makeContainer()

    // TipKit
    BuddyTips.configure()
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
    }
  }
}


// MARK: - Taxi notifications
/// Taxi chat and room notifications, which the Taxi server sends through Buddy's backend with the
/// room in their data and `TAXI_CHAT` as their category.
enum TaxiNotification {
  static let categoryIdentifier = "TAXI_CHAT"
  static let replyActionIdentifier = "TAXI_REPLY"

  /// Lets you reply to a ride's chat from its notification. Unlocking is required, since sending
  /// needs your sign-in, which is only readable while the device is unlocked.
  static var category: UNNotificationCategory {
    let reply = UNTextInputNotificationAction(
      identifier: replyActionIdentifier,
      title: String(localized: "Reply"),
      options: [.authenticationRequired],
      icon: UNNotificationActionIcon(systemImageName: "arrowshape.turn.up.left"),
      textInputButtonTitle: String(localized: "Send"),
      textInputPlaceholder: String(localized: "Message")
    )
    return UNNotificationCategory(
      identifier: categoryIdentifier,
      actions: [reply],
      intentIdentifiers: [INSendMessageIntentIdentifier],
      options: []
    )
  }

  /// The room a Taxi notification is about, or `nil` for any other notification.
  static func roomID(of content: UNNotificationContent) -> String? {
    guard let category = content.userInfo["category"] as? String,
          category.hasPrefix("taxi_") else {
      return nil
    }
    return content.userInfo["room_id"] as? String
  }
}

// MARK: - Feed and Ara notifications
/// Comments and replies on your Feed and Ara posts, which Buddy's backend also keeps in the list on
/// the Feed tab and names there by `inbox_id`.
enum InboxPush {
  static func isInboxPush(_ content: UNNotificationContent) -> Bool {
    guard let category = content.userInfo["category"] as? String else { return false }
    return category.hasPrefix("feed_") || category.hasPrefix("ara_")
  }

  /// The push's data, which FCM delivers as strings.
  static func data(of content: UNNotificationContent) -> [String: String] {
    content.userInfo.reduce(into: [String: String]()) { result, entry in
      if let key = entry.key as? String, let value = entry.value as? String {
        result[key] = value
      }
    }
  }

  /// Opens the post the notification is about and marks it read in the list.
  @MainActor
  static func open(_ data: [String: String]) {
    if let inboxID = data["inbox_id"] {
      let store = Container.shared.notificationInboxStore()
      let authUseCase = Container.shared.authUseCase()
      Task {
        // Signed out, it waits until you sign in again rather than being turned away and lost.
        if let authUseCase {
          for await isAuthenticated in authUseCase.isAuthenticatedPublisher.values where isAuthenticated { break }
        }
        do {
          try await store?.markRead(id: inboxID, wasUnread: false)
          // It may have been read in the list already, so the count is fetched again, not lowered.
          // A failed mark has fetched it already.
          await store?.refresh()
        } catch {}
      }
    }
    switch InboxNotification.Destination(category: data["category"], data: data) {
    case .feedPost(let id, let commentID):
      PendingDeepLink.post(.feedPost(id: id, commentID: commentID))
    case .araPost(let id, let commentID):
      PendingDeepLink.post(.araPost(id: id, commentID: commentID))
    case nil:
      break
    }
  }
}
