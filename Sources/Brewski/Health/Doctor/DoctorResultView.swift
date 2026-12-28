import BrewskiCore
import SwiftUI

/// What the check found, with its own title. For among other things. Belongs in a scroll view.
struct DoctorResultView: View {
    let result: Doctor.Result

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(result.report.headline).look(.heading).accessibilityAddTraits(.isHeader)
                Text("\(result.report.summary) Checked \(result.date.inWords).")
                    .look(.body).foregroundStyle(Look.secondText).lineSpacing(2).textSelection(.enabled)
            }
            DoctorFindings(result: result)
        }
    }
}

/// Everything it found, what has to be done something about first. `DoctorReport` has all the words.
struct DoctorFindings: View {
    let result: Doctor.Result

    private var report: DoctorReport { result.report }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // At most a few dozen: Homebrew has that many checks.
            ForEach(Array(report.findings.enumerated()), id: \.element) { index, finding in
                if index == 0 || report.findings[index - 1].weight != finding.weight {
                    SectionTitle(
                        finding.weight.title,
                        note: report.findings.count { $0.weight == finding.weight }.formatted())
                        .padding(.top, index == 0 ? 0 : 10)
                }
                FindingCard(finding: finding, number: index + 1)
            }
            HomebrewSaid(title: "Everything Homebrew Said", words: report.words, isOpen: report.verdict == .unclear)
                .padding(.top, 4)
        }
        // Another check begins with everything closed.
        .id(result.date)
        .onAppear { AccessibilityNotification.Announcement(report.headline).post() }
    }
}

private struct FindingCard: View {
    let finding: DoctorFinding
    let number: Int

    var body: some View {
        NumberedCard(number: number, isWarning: finding.weight == .problem) {
            Text(finding.title).look(.sectionTitle)
            Text(finding.explanation).look(.description).foregroundStyle(Look.secondText).lineSpacing(2)
            if let advice = finding.advice { Text(advice).look(.description).lineSpacing(2).padding(.top, 2) }
            ForEach(finding.commands, id: \.self) { CommandToCopy(command: $0).padding(.top, 4) }
            HomebrewSaid(title: "What Homebrew Said", words: finding.words.output, isOpen: finding.weight == .unknown)
                .padding(.top, 4)
        } button: {
            EmptyView()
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
        VStack(alignment: .leading, spacing: 8) {
            Button { isShown.toggle() } label: {
                HStack(spacing: 7) {
                    Image(systemName: isShown ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .frame(width: 10)
                    Text(title).layoutPriority(1)
                    if !isShown, let line = words.lines.first(where: { !$0.isEmpty }) {
                        Text(line).look(.output).fontWeight(.regular).truncationMode(.tail)
                    }
                }
                .lineLimit(1)
            }
            .buttonStyle(.text)
            .accessibilityLabel(title)
            .accessibilityHint(isShown ? "Hides it" : "Shows it")
            if isShown { HomebrewWords(title: "Check my Homebrew", words: words) }
        }
    }
}
