import SwiftUI

/// The warning at the top of a deprecated or disabled item.
struct NoticeBanner: View {
    let notice: NoticeWording

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title).font(.headline)
                ForEach(details, id: \.self) { Text($0) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(tint.opacity(0.4)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((["Warning: \(notice.title)."] + details).joined(separator: " "))
        .accessibilityAddTraits(.isStaticText)
    }

    private var details: [String] {
        [notice.reason, notice.date, notice.replacement].compactMap(\.self)
    }

    private var symbol: String {
        switch notice.severity {
        case .discouraged: "exclamationmark.triangle.fill"
        case .unavailable: "xmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch notice.severity {
        case .discouraged: .orange
        case .unavailable: .red
        }
    }
}
