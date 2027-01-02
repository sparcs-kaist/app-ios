//
//  BuddyFeatureMapTests.swift
//  BuddyFeature
//
//  Created by Soongyu Kwon on 02/01/2027.
//

import Testing
import Factory
import BuddyDomain
import BuddyTestSupport

/// Every suite that registers on the shared container goes inside this one, so that no two overlap.
@Suite(.serialized)
enum MapTests {}

@MainActor
func setupMapTestDependencies(
  map: MockCampusMapRepository = MockCampusMapRepository(),
  reviews: MockPlaceReviewRepository = MockPlaceReviewRepository(),
  pins: MockPinnedPlaceRepository = MockPinnedPlaceRepository()
) {
  Container.shared.campusMapRepository.register { map }
  Container.shared.placeReviewRepository.register { reviews }
  Container.shared.pinnedPlaceRepository.register { pins }
  Container.shared.locationService.register { nil }
  Container.shared.analyticsService.register { MockAnalyticsService() }
}

@MainActor
func tearDownMapTestDependencies() {
  Container.shared.campusMapRepository.reset()
  Container.shared.placeReviewRepository.reset()
  Container.shared.pinnedPlaceRepository.reset()
  Container.shared.locationService.reset()
  Container.shared.analyticsService.reset()
}
