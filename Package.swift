// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "service",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Service", targets: ["Service"])
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/async", branch: "main"),
        .package(url: "https://github.com/rule-codes/clock", branch: "main"),
    ],
    targets: [
        .target(
            name: "Service",
            dependencies: [
                .product(name: "Async Shutdown", package: "async")
            ]
        ),
        .testTarget(
            name: "Service Tests",
            dependencies: [
                .target(name: "Service"),
                .product(name: "Async Shutdown", package: "async"),
                .product(name: "Clock Concurrency", package: "clock"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
