import AppKit
import Combine

/// Saved under the same "dock.<name>" keys as version 1 wherever the meaning is
/// the same. Values are JSON, so one unreadable setting never harms another.
final class DockPreferences: ObservableObject {
    // What is in the bar.
    @Published var pins: [DockPin] = []
    @Published var widgets: [DockWidget] = []
    @Published var widgetStyle = WidgetStyle.glass

    // How it looks.
    @Published var style = BarStyle.ID.mac
    @Published var material = BarMaterial.glass
    @Published var tint = "#B4694A"
    @Published var iconSize = 53.0
    /// Added between tiles, in points.
    @Published var spacing = 0.0
    @Published var edgeGap = 5.0
    /// Share of the bar's largest possible corner radius.
    @Published var roundness = BarStyle.appleRoundness
    @Published var magnifies = false
    @Published var magnifiedSize = 80.0
    @Published var showsMarks = true
    @Published var showsBadges = true
    @Published var showsNames = true
    /// Added on every side of the icons, in points.
    @Published var padding = 0.0
    @Published var mark = RunningMark.dot
    @Published var hover = HoverStyle.plate
    @Published var looks = LookBook()
    // Only for taskbars, which don't share the Dock's sizes.
    @Published var taskbarScale = 1.0
    @Published var showsSearch = true
    @Published var startsLeft = false
    /// One button for each window, with its title.
    @Published var showsTitles = false
    @Published var startShortcut = false
    /// How a minimized window gets to its tile. nil: like macOS.
    @Published var flight: FlightShape.Effect?
    /// See `FlightTaste`.
    @Published var flightSpeed = 0.0

    // Where it is and what it does.
    @Published var edge = DockEdge.bottom
    @Published var allDisplays = false
    /// The one display to be on, by its permanent ID. Empty: the main one.
    @Published var display = ""
    @Published var autoHide = false
    @Published var hidesAppleDock = true
    @Published var keepsWindowsClear = true
    @Published var minimizesOnClick = true
    /// A click counts while a window is still flying. Apple's Dock makes one wait.
    @Published var clicksWithoutWaiting = true
    @Published var bounces = true
    @Published var showsRunning = true
    /// Quit a moment ago and not kept. Only for styles that show them.
    @Published var recentApps: [DockPin] = []

    // Window previews.
    @Published var showsPreviews = true
    /// Milliseconds, as long as Windows waits.
    @Published var previewDelay = 400.0
    @Published var previewSize = PreviewSize.medium
    @Published var previewsFullWindow = true
    @Published var previewsMinimized = true
    /// Bundle IDs.
    @Published var ignoredApps: [String] = []

    enum PreviewSize: String, Codable, CaseIterable {
        case small, medium, large
        var height: CGFloat {
            switch self {
            case .small: 104
            case .medium: 132
            case .large: 176
            }
        }
    }

    var peek: PeekSettings {
        PeekSettings(delay: previewDelay / 1000, previewHeight: previewSize.height, showsFullWindow: previewsFullWindow,
                     includesMinimized: previewsMinimized)
    }

    /// What the layout needs to know of these settings. A taskbar has its own size and always lies at the edge.
    func barOptions(for tiles: [DockTile]) -> BarLayout.Options {
        guard let taskbar = BarStyle.with(style).taskbar else { return .init(iconSize: iconSize, spacing: spacing, edgeGap: edgeGap, padding: padding,
                                                                           widgetStyle: widgetStyle, live: LiveCenter.shared.need) }
        return .init(iconSize: taskbar.icon * taskbarScale, titled: showsTitles ? TaskbarTiles.titled(tiles) : [],
                     showsSearch: showsSearch, startsLeft: startsLeft)
    }

    /// The widgets that stand in the bar.
    var shownWidgets: [DockWidget] { widgetStyle.shown(of: widgets) }

    func choose(_ style: WidgetStyle) {
        // It is the only one there, so it has to be there.
        if style == .single, !widgets.contains(.live) { widgets.insert(.live, at: 0) }
        if style != widgetStyle { widgetStyle = style }
    }

    private let store: UserDefaults?
    private var sinks = Set<AnyCancellable>()
    private var defaults: [PartialKeyPath<DockPreferences>: (isOriginal: () -> Bool, restore: () -> Void)] = [:]

    /// nil keeps everything in memory, for tests and pictures.
    init(store: UserDefaults? = .standard) {
        self.store = store
        bind("layout", \.pins, $pins)
        bind("widgets", \.widgets, $widgets)
        bind("widgetStyle", \.widgetStyle, $widgetStyle)
        bind("style", \.style, $style)
        bind("material", \.material, $material)
        bind("tint", \.tint, $tint)
        bind("iconSize", \.iconSize, $iconSize)
        bind("tileSpacing", \.spacing, $spacing)
        bind("edgeGap", \.edgeGap, $edgeGap)
        bind("roundness", \.roundness, $roundness)
        bind("magnifies", \.magnifies, $magnifies)
        bind("magnifiedSize", \.magnifiedSize, $magnifiedSize)
        bind("showIndicators", \.showsMarks, $showsMarks)
        bind("showsBadges", \.showsBadges, $showsBadges)
        bind("showLabels", \.showsNames, $showsNames)
        bind("taskbarScale", \.taskbarScale, $taskbarScale)
        bind("showsSearch", \.showsSearch, $showsSearch)
        bind("startsLeft", \.startsLeft, $startsLeft)
        bind("showsTitles", \.showsTitles, $showsTitles)
        bind("startShortcut", \.startShortcut, $startShortcut)
        bind("edge", \.edge, $edge)
        bind("allDisplays", \.allDisplays, $allDisplays)
        bind("autoHide", \.autoHide, $autoHide)
        bind("hidesAppleDock", \.hidesAppleDock, $hidesAppleDock)
        bind("keepsWindowsClear", \.keepsWindowsClear, $keepsWindowsClear)
        bind("minimizesOnClick", \.minimizesOnClick, $minimizesOnClick)
        bind("clicksWithoutWaiting", \.clicksWithoutWaiting, $clicksWithoutWaiting)
        bind("bounces", \.bounces, $bounces)
        bind("showRunning", \.showsRunning, $showsRunning)
        bind("showsPreviews", \.showsPreviews, $showsPreviews)
        bind("previewDelay", \.previewDelay, $previewDelay)
        bind("previewSize", \.previewSize, $previewSize)
        bind("previewsFullWindow", \.previewsFullWindow, $previewsFullWindow)
        bind("previewsMinimized", \.previewsMinimized, $previewsMinimized)
        bind("ignoredApps", \.ignoredApps, $ignoredApps)
        bind("padding", \.padding, $padding)
        bind("mark", \.mark, $mark)
        bind("hover", \.hover, $hover)
        bind("looks", \.looks, $looks)
        bind("windowAnimation", \.flight, $flight)
        bind("windowAnimationSpeed", \.flightSpeed, $flightSpeed)
        bind("display", \.display, $display)
        bind("recentApps", \.recentApps, $recentApps)
        moveOldMarkSetting()
        iconSize = min(BarStyle.iconSizes.upperBound, max(BarStyle.iconSizes.lowerBound, iconSize))
        roundness = min(1, max(0, roundness))
        taskbarScale = min(Taskbar.scales.upperBound, max(Taskbar.scales.lowerBound, taskbarScale))
        previewDelay = min(1000, max(0, previewDelay))
    }

    func isOriginal(_ settings: [PartialKeyPath<DockPreferences>]) -> Bool { settings.allSatisfy { defaults[$0]?.isOriginal() ?? true } }
    func restore(_ settings: [PartialKeyPath<DockPreferences>]) { settings.forEach { defaults[$0]?.restore() } }

    /// First launch of this version: start from the user's own Dock.
    func adoptAppleLayoutIfNew() {
        guard let store, store.data(forKey: "dock.layout") == nil else { return }
        let old = store.data(forKey: "dock.pins").flatMap { try? JSONDecoder().decode([Lossy<DockPin>].self, from: $0) }
        pins = Self.migrated(old: old?.compactMap(\.value) ?? [], apple: AppleLayout.read())
        // Only for new Docks. Whoever has one already keeps it as it is.
        if store.data(forKey: "dock.widgets") == nil { widgets = [.live] }
        TileIcons.shared.custom.adopt(oldPins: store.data(forKey: "dock.pins"))
        if store.data(forKey: "dock.iconSize") == nil, let size = AppleLayout.iconSize { iconSize = size }
        if store.data(forKey: "dock.edge") == nil, let side = AppleLayout.edge { edge = side }
    }

    /// Version 1 copied Apple's apps, then added a shelf, Downloads, Trash and
    /// Safari of its own. Only what the user added on top is worth keeping.
    static func migrated(old: [DockPin], apple: [DockPin]) -> [DockPin] {
        let invented = ["Downloads", ".Trash"]
        let added = old.filter { pin in
            guard !apple.contains(where: { $0.isSame(as: pin) }), pin.bundleID != "com.apple.Safari" else { return false }
            if pin.kind == .stack { return !pin.children.isEmpty }
            return pin.kind != .folder || !invented.contains(pin.url?.lastPathComponent ?? "")
        }
        return added.reduce(apple) { DockTiles.place($1, before: nil, in: $0) }
    }

    private func bind<Value: Codable & Equatable>(_ name: String, _ property: ReferenceWritableKeyPath<DockPreferences, Value>,
                                                  _ changes: Published<Value>.Publisher) {
        let original = self[keyPath: property]
        defaults[property] = ({ [unowned self] in self[keyPath: property] == original }, { [unowned self] in self[keyPath: property] = original })
        guard let store else { return }
        let key = "dock." + name
        if let data = store.data(forKey: key) {
            // One pin this version can't read must not cost the others.
            if let value = try? JSONDecoder().decode(Value.self, from: data) { self[keyPath: property] = value }
            else if let pins = (try? JSONDecoder().decode([Lossy<DockPin>].self, from: data))?.compactMap(\.value) as? Value {
                self[keyPath: property] = pins
            }
        }
        changes.dropFirst().removeDuplicates().sink { value in
            if let data = try? JSONEncoder().encode(value) { store.set(data, forKey: key) }
        }.store(in: &sinks)
    }
}
