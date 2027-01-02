//
//  Container.swift
//  BuddyDomain
//
//  Created by Soongyu Kwon on 27/01/2026.
//

import Foundation
import Factory

extension Container {

  public var timetableThemeUseCase: Factory<TimetableThemeUseCaseProtocol?> {
    promised()
  }

  // MARK: - Repositories
  public var authRepository: Factory<AuthRepositoryProtocol?> {
    promised()
  }

  public var versionRepository: Factory<VersionRepositoryProtocol?> {
    promised()
  }

  // MARK:  Taxi
  public var taxiRoomRepository: Factory<TaxiRoomRepositoryProtocol?> {
    promised()
  }

  public var taxiUserRepository: Factory<TaxiUserRepositoryProtocol?> {
    promised()
  }

  public var taxiChatRepository: Factory<TaxiChatRepositoryProtocol?> {
    promised()
  }

  public var taxiReportRepository: Factory<TaxiReportRepositoryProtocol?> {
    promised()
  }

  // MARK: Ara
  public var araUserRepository: Factory<AraUserRepositoryProtocol?> {
    promised()
  }

  // MARK: Feed
  public var feedUserRepository: Factory<FeedUserRepositoryProtocol?> {
    promised()
  }

  public var feedImageUseCase: Factory<FeedImageUseCaseProtocol?> {
    promised()
  }

  // MARK: OTL
  public var otlUserRepository: Factory<OTLUserRepositoryProtocol?> {
    promised()
  }

  // MARK: Friend
  public var friendRepository: Factory<FriendRepositoryProtocol?> {
    promised()
  }

  // MARK: Nearby
  public var nearbyRelayRepository: Factory<NearbyRelayRepositoryProtocol?> {
    promised()
  }

  public var nearbyBeaconService: Factory<NearbyBeaconServiceProtocol?> {
    promised()
  }

  // MARK: - Services
  public var locationService: Factory<LocationServiceProtocol?> {
    promised()
  }

  public var sessionBridgeService: Factory<SessionBridgeServiceProtocol?> {
    promised()
  }

  public var crashlyticsService: Factory<CrashlyticsServiceProtocol?> {
    promised()
  }

  public var timetableIndexingService: Factory<TimetableIndexingServiceProtocol?> {
    promised()
  }

  public var taxiChatService: Factory<TaxiChatServiceProtocol?> {
    promised()
  }

  public var taxiUnreadStore: Factory<TaxiUnreadStoreProtocol?> {
    promised()
  }

  public var notificationInboxStore: Factory<NotificationInboxStoreProtocol?> {
    promised()
  }

  public var notificationInboxRepository: Factory<NotificationInboxRepositoryProtocol?> {
    promised()
  }

  public var campusMapRepository: Factory<CampusMapRepositoryProtocol?> {
    promised()
  }

  public var pinnedPlaceRepository: Factory<PinnedPlaceRepositoryProtocol?> {
    promised()
  }

  public var placeReviewRepository: Factory<PlaceReviewRepositoryProtocol?> {
    promised()
  }

  public var analyticsService: Factory<AnalyticsServiceProtocol?> {
    promised()
  }

  // MARK: - Use Cases
  public var authUseCase: Factory<AuthUseCaseProtocol?> {
    promised()
  }
  
  public var fcmUseCase: Factory<FCMUseCaseProtocol?> {
    promised()
  }

  public var taxiQuickReplyUseCase: Factory<TaxiQuickReplyUseCaseProtocol?> {
    promised()
  }

  public var userUseCase: Factory<UserUseCaseProtocol?> {
    promised()
  }

  public var taxiChatUseCase: Factory<TaxiChatUseCaseProtocol?> {
    promised()
  }

  public var taxiLocationUseCase: Factory<TaxiLocationUseCaseProtocol?> {
    promised()
  }

  public var taxiRoomUseCase: Factory<TaxiRoomUseCaseProtocol?> {
    promised()
  }

  public var foundationModelsUseCase: Factory<FoundationModelsUseCaseProtocol?> {
    promised()
  }

  public var v2TimetableUseCase: Factory<TimetableUseCaseProtocol?> {
    promised()
  }

  public var v2ReviewUseCase: Factory<ReviewUseCaseProtocol?> {
    promised()
  }

  public var v2LectureUseCase: Factory<LectureUseCaseProtocol?> {
    promised()
  }

  public var wishlistUseCase: Factory<WishlistUseCaseProtocol?> {
    promised()
  }

  public var v2CourseUseCase: Factory<CourseUseCaseProtocol?> {
    promised()
  }

  public var lectureGradeUseCase: Factory<LectureGradeUseCaseProtocol?> {
    promised()
  }

  public var feedPostUseCase: Factory<FeedPostUseCaseProtocol?> {
    promised()
  }

  public var feedCommentUseCase: Factory<FeedCommentUseCaseProtocol?> {
    promised()
  }
  
  public var feedProfileUseCase: Factory<FeedProfileUseCaseProtocol?> {
    promised()
  }

  public var araBoardUseCase: Factory<AraBoardUseCaseProtocol?> {
    promised()
  }

  public var araCommentUseCase: Factory<AraCommentUseCaseProtocol?> {
    promised()
  }

  public var friendUseCase: Factory<FriendUseCaseProtocol?> {
    promised()
  }

  public var nearbyFriendUseCase: Factory<NearbyFriendUseCaseProtocol?> {
    promised()
  }

  public var timetableSharingUseCase: Factory<TimetableSharingUseCaseProtocol?> {
    promised()
  }
}
