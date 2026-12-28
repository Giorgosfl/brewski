import SwiftUI

/// A line under a list about something that went wrong, with a way to try again.
struct NoteBar: View {
    private let message: String
    private let isBusy: Bool
    private let tryAgain: () -> Void

    init(_ message: String, isBusy: Bool, tryAgain: @escaping () -> Void) {
        self.message = message
        self.isBusy = isBusy
        self.tryAgain = tryAgain
    }

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Look.warning)
                    .accessibilityHidden(true)
                Text(message)
                    .look(.description)
                    // No `fixedSize`, for the same reason as in `ReportText`: a longer text would
                    // push everything else out of the window.
                Spacer()
                Button("Try Again", action: tryAgain)
                    .buttonStyle(.look())
                    .disabled(isBusy)
            }
            .padding(10)
        }
        .background(Look.warningBackground)
        .background(Look.background)
    }
}
