import AppKit
import BrewskiCore
import SwiftUI

/// The picture of an item: its real icon when it is an app on this Mac, and otherwise its cap.
struct ItemIcon: View {
    let item: CatalogItem
    let size: CGFloat
    /// On the header in its own colour.
    var isOnHeader = false

    private let icons = AppIcons.shared
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    init(_ item: CatalogItem, size: CGFloat, isOnHeader: Bool = false) {
        self.item = item
        self.size = size
        self.isOnHeader = isOnHeader
    }

    var body: some View {
        let icon = icons.icon(of: item.id, size: size)
        ZStack {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    // An icon has a rim of nothing around it, and would look smaller than a cap.
                    .frame(width: size * 1.16, height: size * 1.16)
                    .frame(width: size, height: size)
                    .transition(reducesMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                    .accessibilityHidden(true)
            } else {
                Cap(item, size: size, onHeader: isOnHeader)
                    .transition(isOnHeader && !reducesMotion ? .capPop : .opacity)
            }
        }
        // Only on a page of its own. In a list it would happen to every row at once.
        .animation(isOnHeader ? (reducesMotion ? .easeOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.6)) : nil,
                   value: icon == nil)
    }
}

extension AnyTransition {
    /// The cap comes off: up a little, tilted, and gone.
    fileprivate static var capPop: AnyTransition {
        .modifier(active: CapPop(isOff: true), identity: CapPop(isOff: false))
    }
}

private struct CapPop: ViewModifier {
    let isOff: Bool

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(isOff ? 14 : 0))
            .offset(y: isOff ? -10 : 0)
            .opacity(isOff ? 0 : 1)
    }
}

/// The real icons of the apps that Homebrew installed. Found and drawn away from the main thread, and
/// kept, so a list never waits for one.
@Observable
final class AppIcons {
    static let shared = AppIcons()

    private struct Key: Hashable {
        let path: String
        /// In pixels.
        let side: Int
        /// An update can bring a new icon.
        let version: String?
    }

    private var places: [CatalogItem.ID: (path: String, version: String?)] = [:]
    private var images: [Key: NSImage] = [:]
    @ObservationIgnored private var asked: Set<Key> = []

    /// Call it whenever what is installed changes.
    func find(_ items: [InstalledItem], using runner: BrewRunner) async {
        let found = await AppPlaces.icons(of: items, using: runner)
        guard !Task.isCancelled else { return }
        var places: [CatalogItem.ID: (path: String, version: String?)] = [:]
        for item in items { places[item.id] = found[item.id].map { ($0, item.version) } }
        guard places.mapValues(\.path) != self.places.mapValues(\.path)
            || places.mapValues(\.version) != self.places.mapValues(\.version)
        else { return }
        self.places = places
        let paths = Set(places.values.map(\.path))
        images = images.filter { paths.contains($0.key.path) }
        asked = asked.filter { paths.contains($0.path) }
    }

    /// `nil` while there is none, or not yet: then it comes by itself.
    func icon(of id: CatalogItem.ID, size: CGFloat) -> NSImage? {
        guard let place = places[id] else { return nil }
        // Two sizes are enough: one for rows and one for headers.
        let key = Key(path: place.path, side: size > 60 ? 320 : 104, version: place.version)
        if let image = images[key] { return image }
        if asked.insert(key).inserted {
            Task { images[key] = await Self.draw(key) }
        }
        return nil
    }

    @concurrent private nonisolated static func draw(_ key: Key) async -> NSImage? {
        let side = key.side
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: key.path)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current?.imageInterpolation = .high
        icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: side / 2, height: side / 2)) }
    }
}
