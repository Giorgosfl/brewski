import BrewskiCore
import SwiftUI

/// Shown in place of the list when nothing matches.
struct NoResultsView: View {
    let search: SearchModel

    var body: some View {
        if let outcome = search.outcome {
            ContentUnavailableView {
                Label {
                    Text(verbatim: title(for: outcome))
                        .lineLimit(3)
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            } description: {
                Text(verbatim: advice(for: outcome))
            } actions: {
                if outcome.hiddenByFilter > 0, !typed(in: outcome).isEmpty {
                    Button("Search everything") { search.filter = .all }
                }
            }
        }
    }

    private func typed(in outcome: SearchModel.Outcome) -> String {
        outcome.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func title(for outcome: SearchModel.Outcome) -> String {
        let typed = typed(in: outcome)
        let subject = switch outcome.filter {
        case .all: "Nothing"
        case .apps: "No apps"
        case .commandLineTools: "No command-line tools"
        }
        return typed.isEmpty ? "\(subject) to show" : "\(subject) found for “\(typed)”"
    }

    private func advice(for outcome: SearchModel.Outcome) -> String {
        // Nothing was typed, so the only reason is that this part of the catalog isn't here.
        if typed(in: outcome).isEmpty { return "They haven't been loaded yet." }
        // With a hyphen that doesn't break, so the name stays on one line.
        let tools = "Command\u{2011}line tools"
        return switch (outcome.hiddenByFilter, outcome.filter) {
        case (0, _): "Check the spelling, or try a different word for what it does."
        case (1, .apps): "There is 1 match in \(tools)."
        case (1, _): "There is 1 match in Apps."
        case (let count, .apps): "There are \(count.formatted()) matches in \(tools)."
        case (let count, _): "There are \(count.formatted()) matches in Apps."
        }
    }
}
