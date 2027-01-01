import AppKit

/// Processor and memory over the last minutes. Looks every five seconds for the
/// tile, and more often while the panel is open.
final class ActivityMonitor: LiveSource {
    struct Sample: Equatable { var date: Date; var cpu: Double; var memory: Double }

    static let shared = ActivityMonitor()
    /// How long a sample is kept.
    static let span: TimeInterval = 300

    @Published private(set) var samples: [Sample] = []
    private var ticks: [UInt32]?
    private var timer: Timer?
    /// Seconds between two looks.
    private var pace = ActivityMonitor.slow
    static let slow: TimeInterval = 5

    override func start() {
        // Whatever ran while nobody looked is not "now".
        ticks = ProcessorTicks.read()
        run()
        // The first reading needs a moment to compare with.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in if self?.isLive == true { self?.look() } }
    }
    override func stop() { timer?.invalidate() }
    #if DEBUG
    func pretend(_ samples: [Sample]) { self.samples = samples }
    #endif

    var isClose = false { didSet { if isClose != oldValue { pace = isClose ? 2 : Self.slow; if isLive { look(); run() } } } }

    private func run() {
        timer?.invalidate()
        let timer = Timer(timeInterval: pace, repeats: true) { [weak self] _ in self?.look() }
        timer.tolerance = pace / 3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func look() {
        guard let new = ProcessorTicks.read(), let memory = MemoryUse.read() else { return }
        defer { ticks = new }
        guard let ticks, let cpu = ProcessorTicks.load(from: ticks, to: new) else { return }
        let now = Date()
        samples = samples.filter { now.timeIntervalSince($0.date) < Self.span && $0.date <= now } + [Sample(date: now, cpu: cpu, memory: memory.share)]
    }
}

/// The apps that use most. Exists only while the panel shows them.
final class TopApps: LiveSource {
    @Published private(set) var apps: [AppUsage] = []
    private let reader = AppUsageReader()
    private let queue = DispatchQueue(label: "betterdock.top-apps", qos: .utility)
    private var timer: Timer?

    override func start() {
        // The first look only gives something to compare with.
        look()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in if self?.isLive == true { self?.look() } }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.look() }
        timer.tolerance = 0.4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    override func stop() { timer?.invalidate() }

    private func look() {
        var running = NSWorkspace.shared.runningApplications.filter {
            AppUsage.isApp($0.bundleURL, hasDockIcon: $0.activationPolicy == .regular)
        }
        #if DEBUG
        if TestSamples.isActive { running.removeAll { $0.bundleIdentifier?.hasPrefix("com.apple.") != true } }
        #endif
        let names = Dictionary(running.map { ($0.processIdentifier, $0.localizedName ?? "") }, uniquingKeysWith: { first, _ in first })
        queue.async { [weak self, reader] in
            let apps = reader.read(names)
            if let apps { DispatchQueue.main.async { self?.apps = apps } }
        }
    }
}
