import BrewskiCore
import SwiftUI

/// Shown in place of the list when nothing matches.
struct NoResultsView: View {
    let search: SearchModel
    /// How many there are of each kind.
    let counts: [CatalogFilter: Int]
    let open: (CatalogGroup) -> Void

    var body: some View {
        if let outcome = search.outcome {
            VStack(spacing: 36) {
                EmptyState(symbol: "magnifyingglass", title: title(for: outcome), message: advice(for: outcome)) {
                    if !typed(in: outcome).isEmpty {
                        if outcome.filter != .all {
                            Button("Search All Kinds") { search.filter = .all }
                                .buttonStyle(.look(outcome.hiddenByFilter > 0 ? .main : .quiet, .sheet))
                        }
                        Button("Clear Search") { search.text = "" }.buttonStyle(.look(.quiet, .sheet))
                    }
                }
                GroupPills(groups: Array(CatalogGroup.allCases.prefix(6)), alignment: .center, open: open)
            }
        }
    }

    private func typed(in outcome: SearchModel.Outcome) -> String {
        outcome.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func title(for outcome: SearchModel.Outcome) -> String {
        let typed = typed(in: outcome)
        return typed.isEmpty ? "Nothing to show" : "Nothing found for “\(typed)”"
    }

    private func advice(for outcome: SearchModel.Outcome) -> String {
        // Nothing was typed, so the only reason is that this part of the catalog isn't here.
        if typed(in: outcome).isEmpty { return "They haven't been loaded yet." }
        // With a hyphen that doesn't break, so the name stays on one line.
        let tools = "command\u{2011}line tools"
        let count = (counts[outcome.filter] ?? 0).formatted()
        let looked = switch outcome.filter {
        case .all: "\(count) apps and \(tools)"
        case .apps: "\(count) apps"
        case .commandLineTools: "\(count) \(tools)"
        }
        let others = outcome.filter == .apps ? tools : "apps"
        let next = switch outcome.hiddenByFilter {
        case 0: "Check the spelling, try another word, or start from what it does."
        case 1: "There is 1 match among the \(others)."
        case let count: "There are \(count.formatted()) matches among the \(others)."
        }
        return "Brewski looked through the names and descriptions of \(looked). \(next)"
    }
}
