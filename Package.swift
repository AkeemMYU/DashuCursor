// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DashuCursor",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "DashuCursorCore",
            targets: ["DashuCursorCore"]
        ),
        .executable(
            name: "DashuCursor",
            targets: ["DashuCursor"]
        )
    ],
    targets: [
        .target(
            name: "DashuCursorCore",
            path: "Sources/DashuCursorCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .executableTarget(
            name: "DashuCursor",
            dependencies: ["DashuCursorCore"],
            path: "Sources/DashuCursor",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "DashuCursorTests",
            dependencies: ["DashuCursorCore"],
            path: "Tests/DashuCursorTests"
        )
    ]
)
