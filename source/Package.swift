// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HappyStudio",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "HappyStudioCore", targets: ["HappyStudioCore"]),
        .executable(name: "HappyStudio", targets: ["HappyStudio"]),
        .executable(name: "happystudio-smoke", targets: ["HappyStudioSmoke"])
    ],
    targets: [
        .target(
            name: "HappyStudioCore",
            path: "Sources/HappyStudioCore"
        ),
        .executableTarget(
            name: "HappyStudio",
            dependencies: ["HappyStudioCore"],
            path: "Sources/HappyStudio",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVKit"),
                .linkedFramework("Security"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "HappyStudioSmoke",
            dependencies: ["HappyStudioCore"],
            path: "Sources/HappyStudioSmoke"
        ),
        .testTarget(
            name: "HappyStudioCoreTests",
            dependencies: ["HappyStudioCore"],
            path: "Tests/HappyStudioCoreTests"
        )
    ]
)
