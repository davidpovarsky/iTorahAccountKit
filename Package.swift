// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iTorahAccountKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17)],
    products: [
        .library(
            name: "iTorahAccountKit",
            targets: ["iTorahAccountKit"]
        ),
        .library(
            name: "iTorahAccountUI",
            targets: ["iTorahAccountUI"]
        ),
    ],
    targets: [
        .target(
            name: "iTorahAccountKit",
            resources: [.process("Resources")]
        ),
        .target(
            name: "iTorahAccountUI",
            dependencies: ["iTorahAccountKit"],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "iTorahAccountKitTests",
            dependencies: ["iTorahAccountKit"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
