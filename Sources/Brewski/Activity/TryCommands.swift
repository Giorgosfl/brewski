#if DEBUG
    import BrewskiCore
    import SwiftUI

    /// A "Try" menu that runs `scripts/fake-brew`, to see the activity area at work without
    /// changing anything. Only in debug builds, and only when started like this:
    /// `BREWSKI_FAKE_BREW="$PWD/scripts/fake-brew" scripts/run.sh --debug`
    struct TryCommands: Commands {
        let queue: BrewQueue

        /// Never the real `brew`: without a fake one there is no menu.
        private static let runner = ProcessInfo.processInfo.environment["BREWSKI_FAKE_BREW"]
            .map { BrewRunner(executable: URL(filePath: $0)) }

        var body: some Commands {
            if let runner = Self.runner {
                CommandMenu("Try") {
                    button("Succeed", "slow 10 0.3", runner)
                    button("Show Progress", "progress 0.1", runner)
                    button("Fail", "fail", runner)
                    button("Not Start", "succeed", BrewRunner(executable: URL(filePath: "/nowhere/brew")))
                    Divider()
                    // What is in the folder `next`, beside the fake `brew`.
                    change("Change What's Installed", exitCode: 0, runner)
                    change("Change What's Installed and Fail", exitCode: 1, runner)
                    Divider()
                    button("Take Long", "slow 600 0.5", runner)
                    button("Print 300,000 Lines", "many 300000", runner)
                    button("Print Without End", "endless", runner)
                    Divider()
                    button("Ask a Question", "asks", runner)
                    button("Ask for a Password in a Terminal", "asks-terminal", runner)
                    // These need a link to `PretendSudo` next to the fake `brew`. See `scripts/fake-brew`.
                    button("Need the Password", "administrator", runner)
                    button("Need the Password Twice", "administrator password-script", runner)
                    button("Need the Password for Something Long", "administrator password-slow", runner)
                    // Says something once and then nothing for ten minutes. See `BREWSKI_QUIET_AFTER`.
                    button("Say Nothing for a Long Time", "silent 600", runner)
                    button("Ignore Cancel", "stubborn", runner)
                    Button("Queue 100") {
                        for number in 1...100 {
                            let arguments = number % 7 == 0 ? ["fail"] : ["slow", "3", "0.1"]
                            queue.add("Update App \(number)", BrewCommand(arguments), using: runner)
                        }
                    }
                }
            }
        }

        private func change(_ title: String, exitCode: Int, _ runner: BrewRunner) -> some View {
            Button(title) {
                let next = runner.executable.deletingLastPathComponent().appending(path: "next")
                queue.add(title, BrewCommand(["becomes", next.path, "\(exitCode)"]), using: runner)
            }
        }

        private func button(_ title: String, _ arguments: String, _ runner: BrewRunner) -> some View {
            Button(title) {
                queue.add(title, BrewCommand(arguments.split(separator: " ").map(String.init)), using: runner)
            }
        }
    }
#endif
