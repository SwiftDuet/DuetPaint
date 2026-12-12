// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "DuetPaint",
    platforms: [.macOS(.v14)],
    dependencies: [
        // The trait lets the Stroke window be transparent on macOS, where WebKit has no public interface for it.
        .package(url: "https://github.com/SwiftDuet/SwiftDuet.git", branch: "main", traits: ["ApplePrivateAPIs"]),
    ],
    targets: [
        // The application's identity, which sd-cli bundle writes into AppIdentity.swift as Distribute.yaml's profile says.
        .target(name: "SDBundlerMailbox"),
        .executableTarget(
            name: "DuetPaint",
            dependencies: [
                "SDBundlerMailbox",
                .product(name: "SwiftDuet", package: "SwiftDuet"),
            ],
            // The frontend, built by `Scripts/BuildFrontend.py` from `FrontendSource/`, and the icon of the windows.
            resources: [.copy("Frontend"), .copy("Icon.png")],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "DuetPaintTests",
            dependencies: ["DuetPaint"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
    ]
)
