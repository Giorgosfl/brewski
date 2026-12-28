import SwiftUI

/// In the middle of a page with nothing on it: what is going on, and what to do about it.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Look.secondText)
                .frame(width: 64, height: 64)
                .background(Look.fill, in: .circle)
                .accessibilityHidden(true)
            Text(title)
                .look(.heading)
                .lineLimit(3)
                .padding(.top, 18)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .look(.body)
                .foregroundStyle(Look.secondText)
                .lineSpacing(2)
                .padding(.top, 8)
            HStack(spacing: 8) { actions }.padding(.top, 18)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 460)
    }
}

extension EmptyState where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}
