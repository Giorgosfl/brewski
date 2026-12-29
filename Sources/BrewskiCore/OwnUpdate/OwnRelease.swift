import CryptoKit
import Foundation
@preconcurrency import Security

/// A version of Brewski itself, as GitHub describes it.
struct OwnRelease: Equatable, Sendable {
    let version: String
    let zip: URL
    /// What GitHub worked out when the zip was uploaded.
    let sha256: String

    static let newest = URL(string: "https://api.github.com/repos/Giorgosfl/brewski/releases/latest")!

    /// - Parameter answer: From `newest`. GitHub leaves versions for testing out of it.
    init(answer: Data) throws {
        struct Answer: Decodable {
            struct File: Decodable {
                let name: String
                let browser_download_url: URL
                let digest: String?
            }
            let tag_name: String
            let assets: [File]
        }
        let answer = try JSONDecoder().decode(Answer.self, from: answer)
        let version = String(answer.tag_name.trimmingPrefix("v"))
        guard version.wholeMatch(of: /\d+\.\d+\.\d+/) != nil,
              let file = answer.assets.first(where: { $0.name == "Brewski-\(version).zip" }),
              let digest = file.digest, digest.hasPrefix("sha256:")
        else { throw OwnUpdateFailure.unreadable }
        self.version = version
        zip = file.browser_download_url
        sha256 = String(digest.dropFirst("sha256:".count))
    }

    func isNewer(than version: String) -> Bool {
        self.version.compare(version, options: .numeric) == .orderedDescending
    }

    /// Unpacks a downloaded zip in `folder` and returns the app, but only if it is this version of the app
    /// called `identifier`, whole, unchanged and from whoever signed `current`.
    @concurrent func unpack(_ file: URL, in folder: URL, identifier: String, replacing current: URL) async throws -> URL {
        let signer = try Self.signer(of: current)
        let sum = SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe))
        guard sum.map({ String(format: "%02x", $0) }).joined() == sha256 else { throw OwnUpdateFailure.damaged }

        let ditto = await BrewRunner(executable: URL(filePath: "/usr/bin/ditto"))
            .run(BrewCommand(["-x", "-k", file.path, folder.path]))

        let app = folder.appending(path: "Brewski.app")
        guard ditto.outcome == .succeeded,
              let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == identifier,
              info["CFBundleShortVersionString"] as? String == version,
              await Self.isWhole(app, signedBy: signer)
        else { throw OwnUpdateFailure.damaged }
        let mac = ProcessInfo.processInfo.operatingSystemVersion
        if let oldest = info["LSMinimumSystemVersion"] as? String,
           oldest.compare("\(mac.majorVersion).\(mac.minorVersion).\(mac.patchVersion)", options: .numeric) == .orderedDescending {
            throw OwnUpdateFailure.needsMacOS(oldest)
        }
        return app
    }

    private static let checks = DispatchQueue(label: "brewski.signature")

    /// macOS spreads this check over other threads and waits for them. On a Mac with few cores, a few checks at
    /// once can keep all of Swift's threads waiting, and then none is left to do the work. So they have a queue
    /// of their own.
    private static func isWhole(_ app: URL, signedBy signer: SecRequirement?) async -> Bool {
        await withCheckedContinuation { continuation in
            checks.async {
                let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
                var code: SecStaticCode?
                continuation.resume(
                    returning: SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess
                        && SecStaticCodeCheckValidity(code!, flags, signer) == errSecSuccess)
            }
        }
    }

    /// What `app` says a newer version of it has to be signed as: with a Developer ID that is our identifier and
    /// our team at Apple. `nil` without a certificate, because then only that exact build would do.
    private static func signer(of app: URL) throws -> SecRequirement? {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        var text: CFString?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess, let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess, let text = text as String?
        else { throw OwnUpdateFailure.cannotReplace }
        return text.hasPrefix("cdhash") ? nil : requirement
    }
}

public enum OwnUpdateFailure: Error, Equatable, Sendable {
    case unreachable, unreadable, damaged, cannotReplace
    case needsMacOS(String)

    public var text: String {
        switch self {
        case .unreachable: "Brewski couldn't reach GitHub. Check your internet connection and try again."
        case .unreadable: "GitHub's answer about the newest Brewski couldn't be read. Try again later."
        case .damaged: "The download wasn't what it should be, so nothing was installed. Try again later."
        case .cannotReplace: "macOS doesn't let Brewski replace itself where it is now. Move it to Applications, or download the new version yourself."
        case .needsMacOS(let version): "The newest Brewski needs macOS \(version) or newer, and this Mac has an older version. Nothing was changed."
        }
    }
}
