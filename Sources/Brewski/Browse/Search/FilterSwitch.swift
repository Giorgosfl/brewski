import AppKit
import BrewskiCore
import SwiftUI

/// The switch between All, Apps and Command-line tools.
///
/// A segmented `Picker` makes every segment as wide as the longest title. That is too wide
/// for the toolbar of a small window, where the whole switch would then be hidden in a menu.
struct FilterSwitch: NSViewRepresentable {
    @Binding var filter: CatalogFilter

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: CatalogFilter.allCases.map(\.title),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.choose)
        )
        control.segmentDistribution = .fit
        control.setAccessibilityLabel("Show")
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.filter = $filter
        control.selectedSegment = CatalogFilter.allCases.firstIndex(of: filter) ?? 0
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(filter: $filter)
    }

    final class Coordinator: NSObject {
        var filter: Binding<CatalogFilter>

        init(filter: Binding<CatalogFilter>) {
            self.filter = filter
        }

        @objc func choose(_ sender: NSSegmentedControl) {
            filter.wrappedValue = CatalogFilter.allCases[sender.selectedSegment]
        }
    }
}
