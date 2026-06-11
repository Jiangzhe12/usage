// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudeUsage",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "UsageCore", targets: ["UsageCore"]),
        .executable(name: "ClaudeUsageApp", targets: ["ClaudeUsageApp"]),
        .executable(name: "UsageCoreSelfTests", targets: ["UsageCoreSelfTests"])
    ],
    targets: [
        .target(name: "UsageCore"),
        .executableTarget(
            name: "ClaudeUsageApp",
            dependencies: ["UsageCore"]
        ),
        .executableTarget(
            name: "UsageCoreSelfTests",
            dependencies: ["UsageCore"],
            resources: [
                .copy("Fixtures")
            ]
        )
    ]
)
