import BrewskiCore
import SwiftUI

/// What the check found. `DoctorReport` has all the words. Belongs in a scroll view.
struct DoctorResultView: View {
    let result: Doctor.Result

    private var report: DoctorReport { result.report }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol).foregroundStyle(tint).font(.title2).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.headline).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(report.summary).textSelection(.enabled)
                    Text("Checked \(result.date.inWords)").font(.callout).foregroundStyle(.secondary)
                }
            }
            ForEach(DoctorFinding.Weight.allCases, id: \.self) { weight in
                let findings = report.findings.filter { $0.weight == weight }
                if !findings.isEmpty {
                    Text(weight.title).font(.headline).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                    // There are at most a few dozen: Homebrew has that many checks.
                    ForEach(findings) { FindingRow(finding: $0) }
                }
            }
            HomebrewSaid(title: "Everything Homebrew Said", words: report.words, isOpen: report.verdict == .unclear)
        }
        // Another check begins with everything closed.
        .id(result.date)
        .onAppear { AccessibilityNotification.Announcement(report.headline).post() }
    }

    private var symbol: String {
        switch report.verdict {
        case .ready: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .unclear: "questionmark.circle.fill"
        case .findings: worst.symbol
        }
    }

    private var tint: Color {
        switch report.verdict {
        case .ready: .green
        case .failed: .red
        case .unclear: .secondary
        case .findings: worst.tint
        }
    }

    private var worst: DoctorFinding.Weight { report.findings.first?.weight ?? .unknown }
}

private struct FindingRow: View {
    let finding: DoctorFinding

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: finding.weight.symbol)
                .foregroundStyle(finding.weight.tint)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(finding.title).font(finding.weight == .harmless ? .body : .headline)
                Text(finding.explanation).foregroundStyle(.secondary)
                if let advice = finding.advice { Text(advice) }
                ForEach(finding.commands, id: \.self) { CommandToCopy(command: $0) }
                HomebrewSaid(title: "What Homebrew Said", words: finding.words.output, isOpen: finding.weight == .unknown)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
    }
}

/// Homebrew's own words, one press away, and to copy.
struct HomebrewSaid: View {
    private let title: String
    private let words: BrewOutput
    @ViewState private var isShown: Bool

    init(title: String, words: BrewOutput, isOpen: Bool = false) {
        self.title = title
        self.words = words
        _isShown = ViewState(initialValue: isOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button(title, systemImage: isShown ? "chevron.down" : "chevron.right") { isShown.toggle() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityHint(isShown ? "Hides it" : "Shows it")
                if isShown, !words.isEmpty {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(words.text, forType: .string)
                    }
                    .controlSize(.small)
                }
            }
            .font(.callout)
            if isShown { HomebrewWords(words: words) }
        }
    }
}

extension DoctorFinding.Weight {
    fileprivate var symbol: String {
        switch self {
        case .problem: "exclamationmark.triangle.fill"
        case .unknown: "questionmark.circle"
        case .harmless: "info.circle"
        }
    }

    fileprivate var tint: Color {
        switch self {
        case .problem: .orange
        case .unknown, .harmless: .secondary
        }
    }
}
