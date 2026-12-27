// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Brewski",
    platforms: [.macOS(.v15)],
    targets: [
        // Models and logic. No SwiftUI in here, so all of it can be tested.
        .target(name: "BrewskiCore"),
        // The Mac app. Everything is on the main actor unless it says otherwise.
        .executableTarget(
            name: "Brewski",
            dependencies: ["BrewskiCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "BrewskiCoreTests", dependencies: ["BrewskiCore"]),
    ]
)
