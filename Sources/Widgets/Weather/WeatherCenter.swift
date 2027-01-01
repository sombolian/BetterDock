import Combine
import Foundation

/// Loads the forecast for the user's city, at most every 30 minutes and only
/// while a weather tile can be seen.
final class WeatherCenter: LiveSource {
    enum Trouble { case offline, noAnswer }

    static let shared = WeatherCenter()
    static let interval: TimeInterval = 30 * 60

    @Published private(set) var report: WeatherReport?
    @Published private(set) var isLoading = false
    @Published private(set) var trouble: Trouble?

    private let options: WidgetOptions
    private let session: URLSession
    private var timer: Timer?
    private var task: URLSessionDataTask?
    private var lastTry = Date.distantPast
    private var sinks = Set<AnyCancellable>()
    private static let cacheKey = "widget.weatherReport"

    /// - protocols: answer instead of the network, for tests.
    init(options: WidgetOptions = .shared, protocols: [AnyClass]? = nil) {
        self.options = options
        let configuration = URLSessionConfiguration.ephemeral
        // Without a network the request waits for it. Nothing has to ask again and again.
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = Self.interval
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        if let protocols { configuration.protocolClasses = protocols }
        session = URLSession(configuration: configuration)
        super.init()
        if let data = options.store.data(forKey: Self.cacheKey), let saved = try? JSONDecoder().decode(Saved.self, from: data),
           saved.place == options.place {
            report = saved.report
            lastTry = saved.report.loaded
        }
        options.$place.dropFirst().removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.placeChanged() }.store(in: &sinks)
    }

    private struct Saved: Codable { var place: WeatherPlace; var report: WeatherReport }

    override func start() { schedule() }
    override func stop() { timer?.invalidate() }
    /// The widget was removed. A request that still waits for a network goes with it.
    override func detach() { task?.cancel() }

    private func placeChanged() {
        task?.cancel()
        report = nil
        trouble = nil
        lastTry = .distantPast
        if isLive { schedule() }
    }

    /// When the next request may go out. A clock that was set back must not stop the weather.
    static func next(after last: Date, now: Date) -> Date { last > now ? now : max(now, last.addingTimeInterval(interval)) }

    private func schedule() {
        timer?.invalidate()
        guard isLive, options.place != nil else { return }
        let now = Date(), next = Self.next(after: lastTry, now: now)
        if next <= now { return load() }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in self?.load() }
        timer.tolerance = 120
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Also the "Try Again" button.
    func load() {
        guard let place = options.place, !isLoading else { return }
        let before = lastTry
        lastTry = Date()
        isLoading = true
        let task = session.dataTask(with: OpenMeteo.forecastURL(place)) { [weak self] data, response, error in
            let isGood = (response as? HTTPURLResponse)?.statusCode == 200
            let report = isGood ? data.flatMap { try? OpenMeteo.report(from: $0, at: Date()) } : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoading = false
                if (error as? URLError)?.code == .cancelled {
                    if place == self.options.place { self.lastTry = before }
                } else if place == self.options.place { self.finish(report, for: place, error as? URLError) }
                self.schedule()
            }
        }
        waiter.isWaiting = { [weak self] in if self?.isLoading == true { self?.trouble = .offline } }
        task.delegate = waiter
        self.task = task
        task.resume()
    }

    private let waiter = Waiter()
    /// Hears when a request has to wait for a network.
    private final class Waiter: NSObject, URLSessionTaskDelegate {
        var isWaiting: () -> Void = {}
        func urlSession(_ session: URLSession, taskIsWaitingForConnectivity task: URLSessionTask) { DispatchQueue.main.async(execute: isWaiting) }
    }

    private func finish(_ report: WeatherReport?, for place: WeatherPlace, _ error: URLError?) {
        let offline: [URLError.Code] = [.notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed]
        trouble = report != nil ? nil : error.map { offline.contains($0.code) } == true ? .offline : .noAnswer
        guard let report else { return }
        self.report = report
        options.store.set(try? JSONEncoder().encode(Saved(place: place, report: report)), forKey: Self.cacheKey)
    }

    #if DEBUG
    func pretend(_ report: WeatherReport?, trouble: Trouble? = nil) { (self.report, self.trouble, lastTry) = (report, trouble, Date()) }
    #endif

    /// nil when the service can't be reached.
    func search(_ name: String) async -> [WeatherPlace]? {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        var request = URLRequest(url: OpenMeteo.searchURL(name, language: language))
        request.timeoutInterval = 10
        // Someone is looking at the field: say at once that there is no network.
        let configuration = session.configuration
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, _) = try? await session.data(for: request) else { return nil }
        return try? OpenMeteo.places(from: data)
    }
}
