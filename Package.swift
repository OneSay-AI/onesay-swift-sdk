// swift-tools-version: 6.2
import PackageDescription

var products: [Product] = [
    .library(
        name: "OneSayControl",
        targets: ["OneSayControl"]
    ),
    .library(
        name: "OneSayRTCCore",
        targets: ["OneSayRTCCore"]
    ),
]

var packageDependencies: [Package.Dependency] = []

var targets: [Target] = [
    .target(
        name: "OneSayControl",
        path: "Sources/OneSayControl"
    ),
    .target(
        name: "OneSayRTCCore",
        dependencies: ["OneSayControl"],
        path: "Sources/OneSayRTCCore"
    ),
    .testTarget(
        name: "OneSayControlTests",
        dependencies: ["OneSayControl"],
        path: "Tests/OneSayControlTests"
    ),
    .testTarget(
        name: "OneSayRTCCoreTests",
        dependencies: ["OneSayControl", "OneSayRTCCore"],
        path: "Tests/OneSayRTCCoreTests"
    ),
]

#if os(iOS) || os(macOS) || os(visionOS) || os(tvOS)
products.append(
    .library(
        name: "OneSayRTC",
        targets: ["OneSayRTC"]
    )
)
packageDependencies.append(
    .package(url: "https://github.com/livekit/client-sdk-swift.git", from: "2.20.0")
)
targets.append(
    .target(
        name: "OneSayRTC",
        dependencies: [
            "OneSayControl",
            "OneSayRTCCore",
            .product(name: "LiveKit", package: "client-sdk-swift"),
        ],
        path: "Sources/OneSayRTC"
    )
)
#endif

let package = Package(
    name: "OneSaySwift",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
        .visionOS(.v26),
        .tvOS(.v17),
    ],
    products: products,
    dependencies: packageDependencies,
    targets: targets,
    swiftLanguageModes: [.v6]
)
