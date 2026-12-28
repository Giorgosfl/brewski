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
        // Passes the admin password from the app to `sudo`. Depends on nothing, on purpose.
        .executableTarget(name: "BrewskiAsk"),
        // Stands in for `sudo`, so the real one is never run in tests. Not part of the app.
        .executableTarget(name: "PretendSudo", path: "Tests/PretendSudo"),
        .testTarget(
            name: "BrewskiCoreTests",
            // The programs are only started by the tests, but have to be there.
            dependencies: ["BrewskiCore", "BrewskiAsk", "PretendSudo"]
        ),
    ]
)
