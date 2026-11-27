// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "SocialSpecCore",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "SocialSpecCore", targets: ["SocialSpecCore"]),
    ],
    targets: [
        .target(name: "SocialSpecCore"),
        .testTarget(
            name: "SocialSpecCoreTests",
            dependencies: ["SocialSpecCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
