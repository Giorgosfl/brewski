import BrewskiCore
import SwiftUI

/// What there is to look at in Health. Each gets a case here and a view in `HealthView`; `TopBar` has the
/// switch between them.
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

/// The Health section: one area at a time.
struct HealthView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel
    let list: SectionList

    @AppStorage("healthArea") private var area = HealthArea.security

    var body: some View {
        switch area {
        case .security: SecurityView(changes: changes, catalog: catalog, list: list)
        case .phasingOut: PhasingOutView(changes: changes, catalog: catalog, homebrew: homebrew, list: list)
        case .cleanup: CleanupView(changes: changes, homebrew: homebrew)
        case .homebrew: DoctorView(doctor: changes.doctor, homebrew: homebrew)
        }
    }
}

/// For an area that has nothing to say as long as nobody knows what is installed.
struct InstalledUnknownView: View {
    let changes: Changes
    /// What can't be told without it, in one sentence.
    let consequence: String

    var body: some View {
        if let problem = changes.installed.problem, !changes.installed.isRefreshing {
            TroubleView(
                title: "Couldn't check what is installed", consequence: consequence, trouble: problem,
                tryAgain: { changes.installed.startRefresh() })
        } else {
            WaitingView(title: "Looking at what is installed…")
        }
    }
}
