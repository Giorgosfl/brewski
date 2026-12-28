import BrewskiCore
import SwiftUI

/// What there is to look at in Health. Each gets a case here and a view in `HealthView`; the switch
/// between them appears by itself as soon as there are two.
enum HealthArea: String, CaseIterable, Identifiable {
    case security, phasingOut, cleanup, homebrew

    var id: Self { self }

    var title: String {
        switch self {
        case .security: "Security"
        case .phasingOut: "Phasing out"
        case .cleanup: "Clean up"
        case .homebrew: "Homebrew"
        }
    }
}

/// The Health section: one area at a time, with a switch between them in the toolbar.
struct HealthView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel

    @AppStorage("healthArea") private var area = HealthArea.security

    var body: some View {
        content
            .toolbar {
                if HealthArea.allCases.count > 1 {
                    ToolbarItem(placement: .principal) {
                        Picker("Show", selection: $area) {
                            ForEach(HealthArea.allCases) { Text($0.title) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch area {
        case .security: SecurityView(changes: changes, catalog: catalog, homebrew: homebrew)
        case .phasingOut: PhasingOutView(changes: changes, catalog: catalog, homebrew: homebrew)
        case .cleanup: CleanupView(changes: changes, homebrew: homebrew)
        case .homebrew: DoctorView(doctor: changes.doctor, homebrew: homebrew)
        }
    }
}
