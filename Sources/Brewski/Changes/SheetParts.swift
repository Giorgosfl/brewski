import BrewskiCore
import SwiftUI

/// The picture at the top of a question: what it is about, or how serious it is.
struct SheetMark: View {
    static let size: CGFloat = 56

    enum Tone { case plain, quiet, amber, warning, bad }

    private enum Content {
        case item(CatalogItem, badge: String?)
        case symbol(String, Tone)
    }

    private let content: Content
    private var size = Self.size

    /// - Parameter badge: A sign in the corner.
    init(_ item: CatalogItem, badge: String? = nil) { content = .item(item, badge: badge) }

    init(symbol: String, _ tone: Tone = .plain, size: CGFloat = Self.size) {
        content = .symbol(symbol, tone)
        self.size = size
    }

    var body: some View {
        Group {
            switch content {
            case .item(let item, let badge):
                ItemIcon(item, size: size)
                    .overlay(alignment: .bottomTrailing) {
                        if let badge {
                            Image(systemName: badge)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Look.onInk)
                                .frame(width: 26, height: 26)
                                .background(Look.ink, in: .circle)
                                .padding(2)
                                .background(Look.background, in: .circle)
                                .offset(x: 8, y: 6)
                        }
                    }
            case .symbol(let symbol, let tone):
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(tone.front)
                    .frame(width: size, height: size)
                    .background(tone.back, in: .circle)
                    .overlay { if tone == .warning { Circle().strokeBorder(Look.warning, lineWidth: 1.5) } }
            }
        }
        .accessibilityHidden(true)
    }
}

extension JobReport {
    /// Under the title of a question that can't be asked.
    var subtitle: Text { Text("\(message) Nothing was changed.") }
}

extension SheetMark {
    static let trouble = SheetMark(symbol: "exclamationmark.octagon", .bad)
}

extension SheetMark.Tone {
    fileprivate var front: Color {
        switch self {
        case .plain: Look.onInk
        case .quiet: Look.text
        case .amber: Look.onAmber
        case .warning: Look.warning
        case .bad: .white
        }
    }

    fileprivate var back: Color {
        switch self {
        case .plain: Look.ink
        case .quiet: Look.strongFill
        case .amber: Look.amber
        case .warning: Look.warningBackground
        case .bad: Look.badFill
        }
    }
}

/// The title above a part of a question.
struct SheetLabel: View {
    let title: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .bold)).accessibilityAddTraits(.isHeader)
            if let note {
                Text(note).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Look.secondText).lineLimit(1)
            }
        }
    }
}

/// One thing to know, with a sign in front of it.
struct SheetLine: View {
    var symbol = "info.circle"
    var color = Look.secondText
    /// In bold, before the text.
    var lead: String?
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 16)
                .accessibilityHidden(true)
            LeadText(lead: lead, text: text)
        }
        .look(.body)
        .lineSpacing(2)
    }
}

/// The same in a box of its own, for things to choose between.
struct SheetBox: View {
    let symbol: String
    var color = Look.text
    let lead: String
    let text: String

    var body: some View {
        SheetLine(symbol: symbol, color: color, lead: lead, text: text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Panel(corner: Look.Corner.group))
    }
}

private struct LeadText: View {
    let lead: String?
    let text: String

    var body: some View {
        (lead.map { Text("\(Text($0).fontWeight(.semibold)) \(text)") } ?? Text(text))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

/// While Homebrew is still being asked.
struct SheetWait: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).look(.body).foregroundStyle(Look.secondText)
            PouringTube(label: text)
            SlowNote(advice: "You can wait, or cancel.")
        }
    }
}

/// What can be done about a problem, and what Homebrew said about it. The problem itself goes under the title.
struct SheetTrouble: View {
    /// See `WordsOnDemand`.
    let title: String
    let report: JobReport
    let words: BrewOutput
    /// See `RemedyButton`.
    let close: () -> Void
    var goOn: (@MainActor () -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let advice = report.advice {
                VStack(alignment: .leading, spacing: 6) {
                    SheetLabel(title: "What to do")
                    SheetLine(symbol: "arrow.right", color: Look.text, text: advice)
                }
            }
            RemedyButton(remedy: report.remedy, close: close, goOn: goOn)
            WordsOnDemand(title: title, report: report, words: words)
        }
    }
}

/// When whoever is logged in isn't an administrator. Trying again doesn't help then.
struct SheetNeedsAdministrator: View {
    let report: JobReport
    /// What didn't happen, such as "Nothing was installed."
    let outcome: String

    var body: some View {
        VStack(spacing: 8) {
            SheetBox(symbol: "checkmark", color: Look.good, lead: outcome, text: "This Mac is as it was.")
            if let advice = report.advice { SheetBox(symbol: "arrow.right", lead: "What you can do.", text: advice) }
        }
    }
}

/// Homebrew's own warnings about what is about to happen, in full.
struct SheetWarnings: View {
    /// See `WordsOnDemand`.
    let title: String
    let words: BrewOutput

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SheetLabel(title: "Homebrew also says")
            HomebrewWords(title: title, words: words)
        }
    }
}

/// Things that only need to be named.
struct ItemChips: View {
    let items: [CatalogItem]
    /// More than these are only counted.
    private let most = 8

    var body: some View {
        Flow(spacing: 6) {
            ForEach(items.prefix(most)) { item in
                HStack(spacing: 6) {
                    ItemIcon(item, size: 20)
                    Text(item.displayName)
                        .font(.system(size: 13, weight: .semibold, design: item.kind == .commandLineTool ? .monospaced : .default))
                        .lineLimit(1)
                }
                .padding(.leading, 4)
                .padding(.trailing, 10)
                .frame(height: 28)
                .background(Panel(corner: 14))
                .accessibilityElement(children: .combine)
            }
            if items.count > most {
                Text("and \((items.count - most).formatted()) more")
                    .look(.status)
                    .foregroundStyle(Look.secondText)
                    .frame(height: 28)
            }
        }
    }
}

/// A box to tick. Drawn by hand, because the one of macOS takes the accent colour.
struct SheetCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .top, spacing: 10) {
                let shape = RoundedRectangle(cornerRadius: 5)
                shape
                    .fill(configuration.isOn ? Look.ink : .clear)
                    .overlay { shape.strokeBorder(configuration.isOn ? .clear : Look.thirdText, lineWidth: 1.5) }
                    .overlay {
                        if configuration.isOn {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Look.onInk)
                        }
                    }
                    .frame(width: 18, height: 18)
                configuration.label
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

extension View {
    /// Behind Homebrew's own words, and lists of files.
    func outputBox() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return background { shape.fill(Look.fill).overlay { shape.strokeBorder(Look.separator) } }.clipShape(shape)
    }
}

extension CatalogItem {
    /// What it is and its version, for under a title.
    /// - Parameter showsToken: Adds Homebrew's own name.
    func introduction(version: String?, showsToken: Bool) -> Text {
        let name = showsToken ? Text(" \(Text(token).monospaced())") : Text("")
        guard let version, version.lowercased() != "latest" else { return Text("\(kind.title)\(name).") }
        return Text("\(kind.title)\(name), version \(Text(Self.friendly(version)).monospaced()).")
    }
}
