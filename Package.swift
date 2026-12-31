// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProjectHub",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ProjectHubCore",
            targets: ["ProjectHubCore"]
        ),
        .executable(
            name: "ProjectHub",
            targets: ["ProjectHub"]
        ),
        .executable(
            name: "ProjectHubTestRunner",
            targets: ["ProjectHubTestRunner"]
        )
    ],
    targets: [
        .target(
            name: "ProjectHubCore",
            path: "Sources/ProjectHubCore",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("Security"),
                .linkedFramework("PDFKit"),
                .linkedFramework("EventKit"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "ProjectHub",
            dependencies: ["ProjectHubCore"],
            path: "Sources/ProjectHub",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("Charts"),
                .linkedFramework("PDFKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "ProjectHubTestRunner",
            dependencies: ["ProjectHubCore"],
            path: "Sources/ProjectHubTestRunner",
            linkerSettings: [
                .linkedFramework("PDFKit")
            ]
        )
    ]
)
