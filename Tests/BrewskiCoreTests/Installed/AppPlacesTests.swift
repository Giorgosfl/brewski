import Foundation
import Testing

@testable import BrewskiCore

@Suite struct AppPlacesTests {
    private let app = SecurityFixtures.item("sample-zip", kind: .app)

    private func make(_ path: String, in homebrew: FakeHomebrew) throws -> String {
        let folder = homebrew.folder.appending(path: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.path
    }

    @Test func findsAnAppAndItsData() async throws {
        let homebrew = try FakeHomebrew([:])
        let place = try make("Apps/Sample.app", in: homebrew)
        let data = try make("Support/Sample", in: homebrew)
        try homebrew.writeDown("sample-zip", description: """
            {"artifacts": [
                {"app": ["Sample.app"], "target": "\(place)"}, {"binary": ["sample"], "target": "\(data)"},
                {"zap": [{"trash": ["\(data)", "\(data)/Gone", "\(data)*"], "pkgutil": "com.example.sample"}]}
            ]}
            """)
        #expect(await AppPlaces.icons(of: [app, SecurityFixtures.item("sample-get")], using: homebrew.runner) == [app.id: place])
        let found = await AppPlaces.whereabouts(of: app, using: homebrew.runner)
        #expect(found.place == place)
        // Only what is there, and nothing that could be about more than one thing.
        #expect(found.data == [data])
    }

    @Test func saysNothingAboutAnAppThatWasMoved() async throws {
        let homebrew = try FakeHomebrew([:])
        try homebrew.writeDown("sample-zip", description: """
            {"artifacts": [{"app": ["Sample.app"], "target": "\(homebrew.folder.path)/Apps/Sample.app"}]}
            """)
        #expect(await AppPlaces.icons(of: [app], using: homebrew.runner).isEmpty)
        #expect(await AppPlaces.whereabouts(of: app, using: homebrew.runner) == .init(place: nil, data: []))
    }

    @Test func aToolHasAFolderForItsVersion() async throws {
        let homebrew = try FakeHomebrew([:])
        let tool = SecurityFixtures.item("sample-get", "1.0")
        #expect(await AppPlaces.whereabouts(of: tool, using: homebrew.runner).place == nil)
        let version = try make("Cellar/sample-get/1.0", in: homebrew)
        #expect(await AppPlaces.whereabouts(of: tool, using: homebrew.runner).place == version)
        let other = SecurityFixtures.item("sample-get", "2.0")
        #expect(await AppPlaces.whereabouts(of: other, using: homebrew.runner).place == homebrew.folder.path + "/Cellar/sample-get")
    }
}
