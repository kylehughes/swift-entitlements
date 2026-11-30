// swift-tools-version: 6.4

import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .treatAllWarnings(as: .error),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "swift-entitlements",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .watchOS(.v26), .visionOS(.v26)],
    products: [
        .library(name: "Entitlements", targets: ["Entitlements"]),
        .library(name: "EntitlementsUI", targets: ["EntitlementsUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/kylehughes/swift-async-result.git", .upToNextMajor(from: "1.0.0")),
    ],
    targets: [
        .target(
            name: "Entitlements",
            dependencies: [.product(name: "AsyncResult", package: "swift-async-result")],
            swiftSettings: swiftSettings
        ),
        .target(
            name: "EntitlementsUI",
            dependencies: [.target(name: "Entitlements")],
            resources: [.process("Resources/Localizable.xcstrings")],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "EntitlementsTests",
            dependencies: [
                .target(name: "Entitlements"),
                .target(name: "EntitlementsUI"),
            ],
            swiftSettings: swiftSettings
        ),
    ]
)
