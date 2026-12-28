import SwiftUI

/// Appears next to a spinner when that takes longer than usual, so nobody waits without knowing.
/// Takes no space until then.
struct SlowNote: View {
    /// What someone can do besides waiting.
    let advice: String
    /// Only once there is something to see.
    var padding: CGFloat = 0

    @ViewState private var isSlow = false

    static let text = "This takes longer than usual. Another Homebrew command may be running, or macOS may be asking "
        + "something in another window."

    var body: some View {
        VStack(spacing: 0) {
            if isSlow {
                Text("\(Self.text) \(advice)")
                    .look(.description)
                    .foregroundStyle(Look.secondText)
                    .lineSpacing(2)
                    .frame(maxWidth: 460, alignment: .leading)
                    .padding(padding)
            }
        }
        .task {
            guard (try? await Task.sleep(for: Patience.forLooking)) != nil else { return }
            isSlow = true
            AccessibilityNotification.Announcement("\(Self.text) \(advice)").post()
        }
    }
}

/// How long something may take before Brewski says something about it.
enum Patience {
    /// For questions to Homebrew that change nothing. Those normally take a few seconds.
    static var forLooking: Duration { shortened ?? .seconds(30) }
    /// For jobs. `nil` for the usual.
    static var forJobs: Duration? { shortened }

    /// Debug builds can be made impatient, in seconds: `BREWSKI_QUIET_AFTER=5 scripts/run.sh --debug`
    private static var shortened: Duration? {
        #if DEBUG
            return ProcessInfo.processInfo.environment["BREWSKI_QUIET_AFTER"].flatMap(Double.init).map(Duration.seconds)
        #else
            return nil
        #endif
    }
}
