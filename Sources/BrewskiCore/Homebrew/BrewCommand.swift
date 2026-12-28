import Foundation

/// One thing to ask of `brew`, for example `["install", "--cask", "firefox"]`.
///
/// Each argument reaches `brew` exactly as written. No shell is involved, so a name can never
/// turn into a command.
public struct BrewCommand: Hashable, Sendable {
    public var arguments: [String]
    /// Extra environment variables for this command only, such as `HOMEBREW_NO_AUTO_UPDATE`.
    public var environment: [String: String]

    public init(_ arguments: [String], environment: [String: String] = [:]) {
        self.arguments = arguments
        self.environment = environment
    }

    /// As someone would type it.
    public var text: String {
        (["brew"] + arguments).map { argument in
            argument.contains(/^[A-Za-z0-9@%+=:,.\/_-]+$/) ? argument : "'\(argument.replacing("'", with: "'\\''"))'"
        }.joined(separator: " ")
    }

    /// Everything `brew` gets to see.
    /// - Parameter passwordProgram: What `sudo` runs to get the password. `nil` means that it can't.
    func fullEnvironment(
        for executable: URL,
        passwordProgram: String? = nil,
        inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        var full = inherited

        // A Mac app doesn't get the terminal's PATH. Homebrew uses its own to run things, but
        // looks at this one for advice such as "not in your PATH".
        let bin = executable.deletingLastPathComponent()
        let sbin = bin.deletingLastPathComponent().appending(path: "sbin")
        full["PATH"] = [bin.path, sbin.path, "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")
        // Set when something is started from inside `brew`. They would replace the PATH above.
        full["HOMEBREW_BREW_FILE"] = nil
        full["HOMEBREW_PATH"] = nil
        // `brew` refuses to start without this one.
        if full["HOME"] == nil { full["HOME"] = NSHomeDirectory() }

        // Tells programs that the text isn't going to a real terminal.
        full["TERM"] = "dumb"
        // Homebrew's shell scripts let this one win over HOMEBREW_NO_COLOR.
        full["HOMEBREW_COLOR"] = nil
        // Leaves out tips about environment variables, which mean nothing in an app.
        full["HOMEBREW_NO_ENV_HINTS"] = "1"

        full.merge(environment) { _, extra in extra }

        // Last, so nothing can turn these off. Nobody would see Homebrew's own question.
        full["HOMEBREW_NO_ASK"] = "1"
        full["HOMEBREW_NO_COLOR"] = "1"
        // Only a job that may ask for the password gets one, from `PasswordDesk`. Not anything else,
        // and not one that was left in the environment of whoever started Brewski.
        full["SUDO_ASKPASS"] = passwordProgram
        return full
    }
}
