import Foundation
import Network

/// How this Mac is connected. macOS reports every change by itself.
final class NetworkMonitor: LiveSource {
    static let shared = NetworkMonitor()
    enum State: Equatable {
        case wifi, wired, other, offline
        init(_ path: NWPath) {
            guard path.status == .satisfied else { self = .offline; return }
            self = path.usesInterfaceType(.wifi) ? .wifi : path.usesInterfaceType(.wiredEthernet) ? .wired : .other
        }
    }

    @Published private(set) var state = State.wifi
    private var monitor: NWPathMonitor?

    override func start() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let next = State(path)
            if self?.state != next { self?.state = next }
        }
        monitor.start(queue: .main)
        self.monitor = monitor
    }

    override func stop() {
        monitor?.cancel()
        monitor = nil
    }
}
