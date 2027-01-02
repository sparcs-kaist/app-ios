// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "BuddyFeature",
    defaultLocalization: "en-GB",
    platforms: [.iOS(.v26)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "BuddyFeatureTimetable",
            targets: ["BuddyFeatureTimetable"]
        ),
        .library(name: "BuddyFeatureFeed", targets: ["BuddyFeatureFeed"]),
        .library(name: "BuddyFeaturePost", targets: ["BuddyFeaturePost"]),
        .library(name: "BuddyFeatureTaxi", targets: ["BuddyFeatureTaxi"]),
        .library(name: "BuddyFeatureSettings", targets: ["BuddyFeatureSettings"]),
        .library(name: "BuddyFeatureSearch", targets: ["BuddyFeatureSearch"]),
        .library(name: "BuddyFeatureMap", targets: ["BuddyFeatureMap"]),
        .library(name: "BuddyFeatureShared", targets: ["BuddyFeatureShared"])
    ],
    dependencies: [
      .package(path: "../BuddyDomain"),
      .package(path: "../BuddyTestSupport"),
      .package(path: "../BuddyPreviewSupport"),
      .package(path: "../BuddyUI"),
      .package(url: "https://github.com/efremidze/Haptica.git", .upToNextMajor(from: "4.0.1")),
      .package(url: "https://github.com/kean/Nuke.git", .upToNextMajor(from: "12.0.0")),
      .package(
        url: "https://github.com/firebase/firebase-ios-sdk.git",
        .upToNextMajor(from: "12.3.0")
      ),
			.package(
				url: "https://github.com/channel-io/channel-talk-ios-framework",
				.upToNextMajor(from: "13.1.1")
			),
      .package(
        url: "https://github.com/maplibre/maplibre-gl-native-distribution",
        .upToNextMajor(from: "7.1.0")
      ),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "BuddyFeatureTimetable",
            dependencies: [
              "BuddyDomain",
              "Haptica",
              "BuddyFeatureShared",
              "BuddyFeatureMap",
              .product(
                name: "TimetableUI",
                package: "BuddyUI"
              ),
              .product(
                name: "FirebaseAnalytics",
                package: "firebase-ios-sdk"
              ),
            ]
        ),
        .target(
          name: "BuddyFeatureFeed",
          dependencies: [
            "BuddyDomain",
            "BuddyFeatureShared",
            "BuddyFeatureSettings",
            "BuddyPreviewSupport",
            .product(name: "Nuke", package: "Nuke"),
            .product(name: "NukeUI", package: "Nuke"),
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
          ]
        ),
        .target(
          name: "BuddyFeatureSettings",
          dependencies: [
            "BuddyDomain",
            "Haptica",
            "BuddyFeatureShared",
            "BuddyFeaturePost",
            "BuddyFeatureMap",
            "BuddyFeatureTimetable",
            "BuddyPreviewSupport",
            .product(
              name: "TimetableUI",
              package: "BuddyUI"
            ),
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
            .product(name: "Nuke", package: "Nuke"),
            .product(name: "NukeUI", package: "Nuke"),
						.product(
							name: "ChannelIOSDK",
							package: "channel-talk-ios-framework"
						),
          ],
          resources: [
            // Copied, not processed: the licences screen lists the folder.
            .copy("Licences")
          ]
        ),
        .target(
          name: "BuddyFeaturePost",
          dependencies: [
            "BuddyDomain",
            "BuddyFeatureShared",
            "BuddyPreviewSupport",
            .product(name: "TiptapKit", package: "BuddyUI"),
            .product(name: "TiptapUI", package: "BuddyUI"),
            .product(name: "TiptapEditor", package: "BuddyUI"),
            .product(name: "Nuke", package: "Nuke"),
            .product(name: "NukeUI", package: "Nuke"),
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
          ]
        ),
        .target(
          name: "BuddyFeatureTaxi",
          dependencies: [
            "BuddyDomain",
            "BuddyFeatureShared",
            "BuddyFeatureMap",
            "BuddyPreviewSupport",
            "Haptica",
            .product(name: "Nuke", package: "Nuke"),
            .product(name: "NukeUI", package: "Nuke"),
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
          ]
        ),
        .target(
          name: "BuddyFeatureSearch",
          dependencies: [
            "BuddyDomain",
            "BuddyFeatureShared",
            "BuddyFeatureTimetable",
            "BuddyFeaturePost",
            "BuddyFeatureTaxi",
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
          ]
        ),
        .target(
          name: "BuddyFeatureMap",
          dependencies: [
            "BuddyDomain",
            "BuddyFeatureShared",
            .product(name: "TimetableUI", package: "BuddyUI"),
            .product(name: "MapLibre", package: "maplibre-gl-native-distribution"),
            .product(name: "Nuke", package: "Nuke"),
            .product(name: "NukeUI", package: "Nuke"),
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
          ],
          resources: [
            // Copied, not processed: the styles name fonts and sprites by path.
            .copy("MapAssets")
          ]
        ),
        .target(
          name: "BuddyFeatureShared",
          dependencies: [
            "Haptica",
            "BuddyDomain",
            .product(name: "NukeUI", package: "Nuke"),
            .product(
              name: "FirebaseAnalytics",
              package: "firebase-ios-sdk"
            ),
          ]
        ),
        .testTarget(
          name: "BuddyFeatureTimetableTests",
          dependencies: ["BuddyFeatureTimetable", "BuddyTestSupport"]
        ),
        .testTarget(
          name: "BuddyFeatureSettingsTests",
          dependencies: [
            "BuddyFeatureSettings",
            "BuddyTestSupport"
          ]
        ),
        .testTarget(
            name: "BuddyFeatureFeedTests",
            dependencies: [
              "BuddyFeatureFeed",
              "BuddyTestSupport"
            ]
        ),
        .testTarget(
          name: "BuddyFeaturePostTests",
          dependencies: [
            "BuddyFeaturePost",
            "BuddyTestSupport"
          ]
        ),
        .testTarget(
          name: "BuddyFeatureTaxiTests",
          dependencies: [
            "BuddyFeatureTaxi",
            "BuddyTestSupport"
          ]
        ),
        .testTarget(
          name: "BuddyFeatureSearchTests",
          dependencies: [
            "BuddyFeatureSearch",
            "BuddyTestSupport"
          ]
        ),
        .testTarget(
          name: "BuddyFeatureMapTests",
          dependencies: [
            "BuddyFeatureMap",
            "BuddyTestSupport"
          ]
        ),
    ]
)
