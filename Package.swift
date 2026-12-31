// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FreshPastes",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "FreshPastes", targets: ["FreshPastes"])
    ],
    targets: [
        .executableTarget(
            name: "FreshPastes",
            path: "FreshPastes",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "FreshPastesTests",
            dependencies: ["FreshPastes"],
            path: "FreshPastesTests"
        )
    ]
)
