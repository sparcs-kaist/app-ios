//
//  Container.swift
//  BuddyDataiOS
//
//  Created by Soongyu Kwon on 27/01/2026.
//

import Foundation
import Factory
import BuddyDomain
import BuddyDataCore
import BuddyIntents
import Moya

extension Container: @retroactive AutoRegistering {
  private var tokenStorage: Factory<TokenStorageProtocol> {
    self { TokenStorage() }.singleton
  }

  private var userStorage: Factory<UserStorageProtocol> {
    self { UserStorage() }.singleton
  }

  /// Ara authenticates API calls with the Bearer token, but its Django backend tries session
  /// authentication first: a stray `sessionid` cookie makes it treat requests as a browser
  /// session, and every POST then fails its CSRF check with 403. Ara requests carry no cookies.
  private var araSession: Factory<Session> {
    self {
      let configuration = URLSessionConfiguration.default
      configuration.headers = .default
      configuration.httpShouldSetCookies = false
      configuration.httpCookieAcceptPolicy = .never
      configuration.httpCookieStorage = nil
      return Session(configuration: configuration, startRequestsImmediately: false)
    }.singleton
  }

  private var authPlugin: Factory<AccessTokenPlugin> {
    self {
      let tokenStorage = self.tokenStorage.resolve()
      return AccessTokenPlugin { _ in
        return tokenStorage.getAccessToken() ?? ""
      }
    }
  }

  // MARK: - Repositories
  private var timetableThemeRepository: Factory<TimetableThemeRepositoryProtocol> {
    self {
      TimetableThemeRepository(provider: MoyaProvider<TimetableThemeTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var feedPostRepository: Factory<FeedPostRepositoryProtocol> {
    self {
      FeedPostRepository(provider: MoyaProvider<FeedPostTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var feedCommentRepository: Factory<FeedCommentRepositoryProtocol> {
    self {
      FeedCommentRepository(provider: MoyaProvider<FeedCommentTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var feedImageRepository: Factory<FeedImageRepositoryProtocol> {
    self {
      FeedImageRepository(provider: MoyaProvider<FeedImageTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }
  
  private var feedProfileRepository: Factory<FeedProfileRepositoryProtocol> {
    self {
      FeedProfileRepository(provider: MoyaProvider<FeedProfileTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }
  
  private var fcmRepository: Factory<FCMRepositoryProtocol> {
    self {
      FCMRepository(provider: MoyaProvider<FCMTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var notificationInboxProvider: Factory<MoyaProvider<NotificationInboxTarget>> {
    self {
      MoyaProvider<NotificationInboxTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ])
    }
  }

  private var araBoardRepository: Factory<AraBoardRepositoryProtocol> {
    self {
      AraBoardRepository(
        provider: MoyaProvider<AraBoardTarget>(
          session: self.araSession.resolve(),
          plugins: [
            ApplicationNamePlugin(),
            self.authPlugin.resolve()
          ]
        )
      )
    }
  }

  private var araCommentRepository: Factory<AraCommentRepositoryProtocol> {
    self {
      AraCommentRepository(provider: MoyaProvider<AraCommentTarget>(session: self.araSession.resolve(), plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var otlTimetableRepository: Factory<OTLTimetableRepositoryProtocol> {
    self {
      OTLTimetableRepository(provider: MoyaProvider<OTLTimetableTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var otlReviewRepository: Factory<OTLReviewRepositoryProtocol> {
    self {
      OTLReviewRepository(provider: MoyaProvider<OTLReviewTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var otlLectureRepository: Factory<OTLLectureRepositoryProtocol> {
    self {
      OTLLectureRepository(provider: MoyaProvider<OTLLectureTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var otlCourseRepository: Factory<OTLCourseRepositoryProtocol> {
    self {
      OTLCourseRepository(provider: MoyaProvider<OTLCourseTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
  }

  private var friendRepositoryImpl: Factory<FriendRepositoryProtocol> {
    self {
      FriendRepository(provider: MoyaProvider<FriendTarget>(plugins: [
        self.authPlugin.resolve()
      ]))
    }
  }

  private var nearbyRelayRepositoryImpl: Factory<NearbyRelayRepositoryProtocol> {
    self {
      // Mailbox long polls wait up to 20 s server-side, so allow well beyond that.
      let configuration = URLSessionConfiguration.default
      configuration.timeoutIntervalForRequest = 40
      return NearbyRelayRepository(provider: MoyaProvider<NearbyRelayTarget>(
        session: Session(configuration: configuration, startRequestsImmediately: false),
        plugins: [self.authPlugin.resolve()]
      ))
    }
  }

  // MARK: - Services
  private var authenticationService: Factory<AuthenticationServiceProtocol> {
    self {
      MainActor.assumeIsolated {
        AuthenticationService(authRepository: self.authRepository.resolve())
      }
    }.singleton
  }

  public func autoRegister() {

    // MARK: - Repositories
    authRepository.register {
      AuthRepository(provider: MoyaProvider<AuthTarget>(plugins: [ApplicationNamePlugin()]))
    }

    versionRepository.register {
      VersionRepository(provider: MoyaProvider<VersionTarget>(plugins: [ApplicationNamePlugin()]))
    }

    // MARK: Taxi
    taxiRoomRepository.register {
      TaxiRoomRepository(provider: MoyaProvider<TaxiRoomTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }

    taxiUserRepository.register {
      TaxiUserRepository(provider: MoyaProvider<TaxiUserTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }

    taxiChatRepository.register {
      TaxiChatRepository(
        provider: MoyaProvider<TaxiChatTarget>(plugins: [ApplicationNamePlugin(), self.authPlugin.resolve()])
      )
    }

    taxiReportRepository.register {
      TaxiReportRepository(
        provider: MoyaProvider<TaxiReportTarget>(plugins: [ApplicationNamePlugin(), self.authPlugin.resolve()])
      )
    }

    // MARK: Ara
    araUserRepository.register {
      AraUserRepository(provider: MoyaProvider<AraUserTarget>(session: self.araSession.resolve(), plugins: [ApplicationNamePlugin(), self.authPlugin.resolve()]))
    }

    // MARK: Feed
    feedUserRepository.register {
      FeedUserRepository(provider: MoyaProvider<FeedUserTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }

    feedImageUseCase.register {
      FeedImageUseCase(
        feedImageRepository: self.feedImageRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    // MARK: OTL
    otlUserRepository.register {
      OTLUserRepository(provider: MoyaProvider<OTLUserTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }

    // MARK: Friend
    friendRepository.register {
      self.friendRepositoryImpl.resolve()
    }

    // MARK: Nearby
    nearbyRelayRepository.register {
      self.nearbyRelayRepositoryImpl.resolve()
    }

    // MARK: - Services
    nearbyBeaconService.register {
      NearbyBeaconService()
    }
    .scope(.singleton)

    locationService.register {
      LocationService()
    }

    sessionBridgeService.register {
      SessionBridgeService()
    }
    .scope(.singleton)

    crashlyticsService.register {
      CrashlyticsService()
    }

    // One instance, so reindex requests from every timetable change coalesce.
    timetableIndexingService.register {
      TimetableEntityIndexer()
    }
    .scope(.singleton)

    taxiChatService.register {
      TaxiChatService(tokenStorage: self.tokenStorage.resolve())
    }
    .scope(.singleton)

    taxiUnreadStore.register {
      TaxiUnreadStore(
        taxiRoomRepository: self.taxiRoomRepository.resolve(),
        makeTaxiChatService: { self.taxiChatService.resolve() },
        userUseCase: self.userUseCase.resolve(),
        authUseCase: self.authUseCase.resolve()
      )
    }
    .scope(.singleton)

    notificationInboxRepository.register {
      NotificationInboxRepository(provider: self.notificationInboxProvider.resolve())
    }

    campusMapRepository.register {
      // Everything on the map is public, so its requests carry no sign-in.
      CampusMapRepository(provider: MoyaProvider<CampusMapTarget>(plugins: [ApplicationNamePlugin()]))
    }
    .scope(.singleton)

    pinnedPlaceRepository.register {
      PinnedPlaceRepository(provider: MoyaProvider<PinnedPlaceTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }
    .scope(.singleton)

    placeReviewRepository.register {
      PlaceReviewRepository(provider: MoyaProvider<PlaceReviewTarget>(plugins: [
        ApplicationNamePlugin(),
        self.authPlugin.resolve()
      ]))
    }

    notificationInboxStore.register {
      NotificationInboxStore(
        repository: self.notificationInboxRepository.resolve(),
        authUseCase: self.authUseCase.resolve()
      )
    }
    .scope(.singleton)

    analyticsService.register {
      AnalyticsService()
    }

    // MARK: - Use Cases
    authUseCase.register {
      let useCase = AuthUseCase(
        authenticationService: self.authenticationService.resolve(),
        tokenStorage: self.tokenStorage.resolve(),
        araUserRepository: self.araUserRepository.resolve(),
        otlUserRepository: self.otlUserRepository.resolve(),
        taxiUserRepository: self.taxiUserRepository.resolve(),
        fcmUseCase: self.fcmUseCase.resolve()
      )
      AuthRetryConfig.tokenRefresher = { [weak useCase] in
        guard let useCase else { throw NetworkError.unauthorized }
        try await useCase.refreshAccessToken(force: true)
      }
      // NOTE: We intentionally do NOT reconnect the taxi socket on token refresh.
      // The socket authenticates once at its handshake and the server keeps that
      // session valid, so new chats keep arriving. Only a room's chats asked for by
      // the chat screen need the socket on the current token, as Taxi sends them to
      // the socket of the requesting token: TaxiChatUseCase reconnects it then, with
      // a new manager, since rejoining on the old one reuses the old token's headers
      // (which once left chats hanging on the loading spinner).
      return useCase
    }
    .scope(.singleton)
    
    fcmUseCase.register {
      FCMUseCase(fcmRepository: self.fcmRepository.resolve())
    }
    .scope(.singleton)

    taxiQuickReplyUseCase.register {
      TaxiQuickReplyUseCase(taxiChatRepository: self.taxiChatRepository.resolve())
    }

    userUseCase.register {
      UserUseCase(
        taxiUserRepository: self.taxiUserRepository.resolve(),
        feedUserRepository: self.feedUserRepository.resolve(),
        araUserRepository: self.araUserRepository.resolve(),
        otlUserRepository: self.otlUserRepository.resolve(),
        userStorage: self.userStorage.resolve()
      )
    }
    .scope(.singleton)

    taxiChatUseCase.register {
      TaxiChatUseCase(
        taxiChatService: self.taxiChatService.resolve(),
        userUseCase: self.userUseCase.resolve(),
        taxiChatRepository: self.taxiChatRepository.resolve(),
        taxiRoomRepository: self.taxiRoomRepository.resolve(),
        authUseCase: self.authUseCase.resolve()
      )
    }

    taxiLocationUseCase.register {
      TaxiLocationUseCase(taxiRoomRepository: self.taxiRoomRepository.resolve())
    }

    taxiRoomUseCase.register {
      TaxiRoomUseCase(
        taxiRoomRepository: self.taxiRoomRepository.resolve(),
        userStorage: self.userStorage.resolve()
      )
    }

    foundationModelsUseCase.register {
      FoundationModelsUseCase()
    }

    v2TimetableUseCase.register {
      let cache: TimetableCache? = TimetableCacheContainer.shared
        .map { TimetableCache(modelContainer: $0) }
      return TimetableUseCase(
        otlTimetableRepository: self.otlTimetableRepository.resolve(),
        cache: cache,
        sessionBridgeService: self.sessionBridgeService.resolve(),
        crashlyticsService: self.crashlyticsService.resolve(),
        timetableIndexingService: self.timetableIndexingService.resolve()
      )
    }

    v2ReviewUseCase.register {
      ReviewUseCase(
        otlReviewRepository: self.otlReviewRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    v2LectureUseCase.register {
      LectureUseCase(
        otlLectureRepository: self.otlLectureRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    wishlistUseCase.register {
      WishlistUseCase(
        otlUserRepository: self.otlUserRepository.resolve(),
        userUseCase: self.userUseCase.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    v2CourseUseCase.register {
      CourseUseCase(
        otlCourseRepository: self.otlCourseRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    lectureGradeUseCase.register {
      (try? LectureGradeUseCase.makeContainer()).map { LectureGradeUseCase(modelContainer: $0) }
    }
    .scope(.singleton)

    timetableThemeUseCase.register {
      TimetableThemeUseCase(
        timetableThemeRepository: self.timetableThemeRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    feedPostUseCase.register {
      FeedPostUseCase(
        feedPostRepository: self.feedPostRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    feedCommentUseCase.register {
      FeedCommentUseCase(
        feedCommentRepository: self.feedCommentRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }
    
    feedProfileUseCase.register {
      FeedProfileUseCase(
        feedProfileRepository: self.feedProfileRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    araBoardUseCase.register {
      AraBoardUseCase(
        araBoardRepository: self.araBoardRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    araCommentUseCase.register {
      AraCommentUseCase(
        araCommentRepository: self.araCommentRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    friendUseCase.register {
      FriendUseCase(
        friendRepository: self.friendRepositoryImpl.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    timetableSharingUseCase.register {
      TimetableSharingUseCase(
        otlTimetableRepository: self.otlTimetableRepository.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }

    nearbyFriendUseCase.register {
      NearbyFriendUseCase(
        beaconService: self.nearbyBeaconService.resolve(),
        relayRepository: self.nearbyRelayRepositoryImpl.resolve(),
        friendUseCase: self.friendUseCase.resolve(),
        crashlyticsService: self.crashlyticsService.resolve()
      )
    }
  }
}
