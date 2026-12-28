import Foundation
import Network
import Observation

/// Whether this Mac is online at all. Installing can't work without, so it isn't offered then.
@Observable
final class Connection {
    static let shared = Connection()

    private(set) var isOffline = false

    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        #if DEBUG
            // To see what that looks like: BREWSKI_OFFLINE=1
            if ProcessInfo.processInfo.environment["BREWSKI_OFFLINE"] != nil {
                isOffline = true
                return
            }
        #endif
        monitor.pathUpdateHandler = { path in
            let isOffline = path.status == .unsatisfied
            Task { @MainActor in
                // Only when it changes, because everything with an install button looks at it.
                if Connection.shared.isOffline != isOffline { Connection.shared.isOffline = isOffline }
            }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}
