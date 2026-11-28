// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "Entitlements",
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
            dependencies: [.product(name: "AsyncResult", package: "swift-async-result")]
        ),
        .target(
            name: "EntitlementsUI",
            dependencies: [.target(name: "Entitlements")],
            resources: [.process("Resources/Localizable.xcstrings")]
        ),
        .testTarget(
            name: "EntitlementsTests",
            dependencies: [
                .target(name: "Entitlements"),
                .target(name: "EntitlementsUI"),
                .product(name: "AsyncResult", package: "swift-async-result"),
            ]
        ),
    ]
)
