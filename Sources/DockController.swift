import AppKit
import Combine

/// Knows what is running, keeps the bars up to date and carries out clicks.
final class DockController: ObservableObject {
    let preferences: DockPreferences
    var openSettings: (String?) -> Void = { _ in }

    let engine = WindowEngine.shared
    let peek = PeekController()
    let popover = GlassPopover()
    private let previewPlayer = PreviewPlayer()
    var volumeLabel: DispatchWorkItem?
    private(set) lazy var live: LiveControl = {
        let live = LiveControl { [weak self] in self?.liveHome($0) }
        live.hasHub = { [weak self] in self?.preferences.widgetStyle == .single }
        return live
    }()
    let label = NameLabel()
    let flights = WindowFlights()
    private let minimizeButton = MinimizeButton()
    private let fitter = WindowFitter()
    private let fullScreen = FullScreenWatch()
    private let attention = AttentionWatch()
    let takeover = DockTakeover()
    private lazy var strip = DockStrip()
    private lazy var startShortcut = StartShortcut()
    private(set) var bars: [CGDirectDisplayID: BarWindow] = [:]
    @Published private(set) var tiles: [DockTile] = []

    private var running: [RunningApp] = []
    /// Most recently active first.
    private var recent: [pid_t] = []
    private var badges: [String: String] = [:]
    private(set) var trashIsFull = false
    /// The tile whose right-click menu is open.
    var menuTile: (id: DockTile.ID, bar: BarView)? { didSet { updateHeld() } }
    private var previewBar: BarView?
    /// What the last click on a tile did to a window. See `ClickAction.decide`.
    var lastClick: (window: WindowInfo.ID, pid: pid_t, isOpening: Bool, time: TimeInterval)?
    /// Apps a click has just brought forward. One that quits right then is opened again.
    private var clicked: [pid_t: (tile: DockTile, time: TimeInterval)] = [:]
    /// The tile whose name is showing, or was last.
    var named: (id: DockTile.ID, bar: BarView)?
    /// The preview was opened, or confirmed, by a click on this tile.
    var clickedPreview: DockTile.ID?
    /// Apps that have windows. When these change, an app may have come or gone.
    private var windowed: Set<pid_t> = []
    /// The windows of apps with a badge, with their titles.
    private var badgedTitles: [String] = []
    /// Finder reports that it has launched long before anything can be seen of it.
    var bouncesUntilWindow: DockTile.ID?
    private var launching: [DockTile.ID: DispatchWorkItem] = [:]
    /// Apps macOS has announced but may not list yet.
    private var starting: [pid_t: NSRunningApplication] = [:]
    /// Apps that want attention, and the tiles that jump for them.
    private var calling: [pid_t: DockTile.ID] = [:]
    /// An app can give up its place in the Dock while it runs. Only the app
    /// object itself tells, and it has to be kept for as long as it is observed.
    private var policies: [pid_t: (app: NSRunningApplication, token: NSKeyValueObservation)] = [:]

    private var sinks = Set<AnyCancellable>()
    private var tokens: [NSObjectProtocol] = []
    private var timer: Timer?
    private var lastPoll: TimeInterval = 0
    private var isPolling = false
    private var soon: DispatchWorkItem?
    /// Kept items that no longer exist.
    private var gone: Set<DockPin.ID> = []
    private var isLooking = false
    private let kept = DispatchQueue(label: "betterdock.kept", qos: .utility)
    private let escape = EscapeKey()
    private var updatePending = false
    private var isStarted = false

    init(preferences: DockPreferences) { self.preferences = preferences }

    // MARK: Lifecycle

    func start() {
        guard !isStarted else { return }
        isStarted = true
        preferences.adoptAppleLayoutIfNew()
        engine.start()
        listen()
        strip?.onAppleChange = { [weak self] in self?.takeover.repair() }
        applyAppleDock()
        peek.onVisibilityChange = { [weak self] isVisible in
            if !isVisible { self?.clickedPreview = nil }
            self?.escape.isOn = isVisible
            self?.updateHeld()
            self?.recheckHiding()
        }
        peek.onTargetChange = { [weak self] in
            guard let self else { return }
            if let screen = peek.target?.screen { previewBar = bars.values.first { $0.screen == screen }?.view }
            previewPlayer.watch(peek.target.flatMap { target in self.tiles.first { $0.id == target.key }?.bundleID })
            updateHeld()
        }
        peek.transportOf = { [weak self] target in
            guard let self, let tile = self.tiles.first(where: { $0.id == target.key }) else { return nil }
            return self.previewPlayer.transport(for: tile.bundleID)
        }
        previewPlayer.onChange = { [weak self] in self?.peek.transportChanged() }
        escape.pressed = { [weak self] in self?.peek.dismiss() }
        popover.onClose = { [weak self] in
            self?.updateHeld()
            self?.recheckHiding()
        }
        flights.landing = { [weak self] in self?.landing(for: $0) }
        flights.taste = { [preferences] in FlightTaste(choice: preferences.flight, speed: preferences.flightSpeed) }
        flights.mayTouch = { TestPlacement.mayTouch($0.bundleURL ?? $0.executableURL) }
        flights.turnsRound = { [weak self] in self?.preferences.clicksWithoutWaiting ?? true }
        flights.start()
        engine.takesOver = { [weak self] in self?.flights.take($0, $1, reports: .atStart, completion: $2) ?? false }
        readApps()
        update()
        poll()
        fitter.start()
        minimizeButton.flyable = { [weak self] in self?.flights.flyable($0) ?? [] }
        minimizeButton.onPress = { [weak self] in self?.flights.prepare($0) }
        minimizeButton.start()
        fullScreen.onChange = { [weak self] in self?.applyFullScreen() }
        fullScreen.start()
        attention.onChange = { [weak self] in self?.attentionChanged($0, wants: $1) }
        attention.start()
        TimerCenter.resume()
    }

    /// Nothing of ours may sit on top of a film, a game or a full-screen window.
    private func applyFullScreen() {
        for (id, bar) in bars {
            let away = fullScreen.displays.contains(id)
            guard away != bar.isAway else { continue }
            if away {
                peek.dismiss()
                popover.close()
                label.hide()
            }
            bar.isAway = away
            if away { live.follow() }
        }
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        fitter.stop()
        minimizeButton.stop()
        fullScreen.stop()
        engine.takesOver = nil
        flights.finishAll()
        timer?.invalidate()
        if hidesAppleDock { strip?.claim(nil, edge: .bottom, screen: ScreenSpace.flip(NSScreen.screens.first?.frame ?? .zero)) }
        bars.values.forEach { $0.close() }
        bars = [:]
        if !TestPlacement.isActive { takeover.end() }
    }

    func permissionsChanged() {
        engine.start()
        minimizeButton.refresh()
        poll()
        scheduleUpdate()
    }

    private func listen() {
        let workspace = NSWorkspace.shared.notificationCenter
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping (DockController, Notification) -> Void) {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                if let self { act(self, note) }
            })
        }
        func app(_ note: Notification) -> NSRunningApplication? {
            note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        }
        on(workspace, NSWorkspace.didActivateApplicationNotification) { controller, note in
            if let pid = app(note)?.processIdentifier {
                controller.recent = [pid] + controller.recent.filter { $0 != pid }
                controller.attentionChanged(pid, wants: false)
            }
            controller.appsChanged()
            // What was unread is read by then.
            controller.pollSoon()
        }
        on(workspace, NSWorkspace.willLaunchApplicationNotification) { controller, note in
            if let app = app(note) { controller.launchBegan(app) }
        }
        on(workspace, NSWorkspace.didLaunchApplicationNotification) { controller, note in
            if let app = app(note) { controller.starting[app.processIdentifier] = nil }
            controller.appsChanged()
            if let id = app(note).map(Self.tileID), id != controller.bouncesUntilWindow { controller.endBounce(id) }
        }
        on(.default, .NSCalendarDayChanged) { _, _ in TileIcons.shared.refresh() }
        on(workspace, Notification.Name("NSWorkspaceIconAppearanceConfigurationDidChangeNotification")) { _, _ in TileIcons.shared.refresh() }
        // Browsers announce it. The folder jumps once, as in Apple's Dock.
        on(DistributedNotificationCenter.default(), Notification.Name("com.apple.DownloadFileFinished")) { controller, note in
            guard let path = note.object as? String, let id = DockTiles.folder(of: path, in: controller.tiles)?.id else { return }
            controller.bars.values.forEach { $0.view.bounceOnce(id) }
        }
        on(workspace, NSWorkspace.didTerminateApplicationNotification) { controller, note in
            if let app = app(note) {
                controller.starting[app.processIdentifier] = nil
                controller.attentionChanged(app.processIdentifier, wants: false)
                controller.endBounce(Self.tileID(app)) // one that quit or crashed while it was starting
            }
            controller.appsChanged()
            if let pid = app(note)?.processIdentifier { controller.appQuit(pid) }
        }
        on(workspace, NSWorkspace.didWakeNotification) { controller, _ in controller.poll() }
        on(.default, NSApplication.didChangeScreenParametersNotification) { controller, _ in controller.scheduleUpdate() }
        engine.changed.sink { [weak self] in self?.windowsChanged(); self?.fullScreen.windowsChanged() }.store(in: &sinks)
        preferences.objectWillChange.sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &sinks)
        LiveCenter.shared.$need.removeDuplicates().dropFirst().sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &sinks)
        takeover.$state.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleUpdate() }.store(in: &sinks)
        preferences.$hidesAppleDock.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyAppleDock() }.store(in: &sinks)
        TileIcons.shared.custom.renew()
        TileIcons.shared.custom.objectWillChange.sink { [weak self] in self?.scheduleUpdate() }.store(in: &sinks)
        TileIcons.shared.changed.sink { [weak self] in self?.bars.values.forEach { $0.view.redraw() } }.store(in: &sinks)
        ClosedFolders.shared.follow(preferences.$pins)
        // Room for a taskbar's clock depends on how the region writes the time.
        on(.default, NSLocale.currentLocaleDidChangeNotification) { controller, _ in controller.scheduleUpdate() }
        preferences.$pins.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.lookForKept() }.store(in: &sinks)

        // Unread counts have no event of their own. Slow, and in the background.
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.poll() }
        timer.tolerance = 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private static func tileID(_ app: NSRunningApplication) -> DockTile.ID {
        "app:" + AppIdentity.key(bundleID: app.bundleIdentifier ?? "", url: app.bundleURL ?? app.executableURL,
                                 fallback: "pid:\(app.processIdentifier)")
    }

    // MARK: Apple's Dock

    var hidesAppleDock: Bool { preferences.hidesAppleDock && !TestPlacement.isActive }

    func applyAppleDock() {
        guard isStarted, !TestPlacement.isActive else { return }
        if preferences.hidesAppleDock { takeover.replace() } else { takeover.share() }
    }

    /// Badges and the Trash, which only Apple's Dock knows.
    func poll() {
        guard !isPolling, isStarted else { return }
        isPolling = true
        lastPoll = ProcessInfo.processInfo.systemUptime
        takeover.repair()
        lookForKept()
        let canRead = PermissionCenter.shared.isGranted(.accessibility)
        AppleDockReader.shared.queue.async { [weak self] in
            let badges = canRead ? AppleDockReader.shared.badges() : [:]
            let full = Self.readsTrashIsFull()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPolling = false
                guard badges != self.badges || full != self.trashIsFull else { return }
                self.badges = badges
                self.trashIsFull = full
                self.scheduleUpdate()
            }
        }
    }

    /// Where everything the user keeps is now. Comes with the regular check and
    /// never wakes the Mac by itself. A server that doesn't answer holds up only this.
    private func lookForKept() {
        guard !isLooking, isStarted else { return }
        isLooking = true
        let asked = preferences.pins, known = gone.intersection(asked.map(\.id))
        kept.async { [weak self] in
            var finding = KeptItems.look(for: asked)
            // Some programs save by moving the old file away first. Only what is still so a moment later counts.
            if KeptItems.isNews(finding, asked: asked, gone: known) {
                Thread.sleep(forTimeInterval: 1)
                finding = KeptItems.look(for: asked)
            }
            DispatchQueue.main.async {
                self?.isLooking = false
                self?.took(finding, asked: asked)
            }
        }
    }

    func took(_ finding: KeptItems.Finding, asked: [DockPin]) {
        let gone = self.gone.subtracting(asked.map(\.id)).union(finding.gone)
        if gone != self.gone { self.gone = gone; scheduleUpdate() }
        let pins = KeptItems.merge(finding.pins, asked: asked, into: preferences.pins)
        if pins != preferences.pins { preferences.pins = pins }
    }

    /// Apple's Dock keeps this up to date, hidden or not.
    static func readsTrashIsFull() -> Bool {
        CFPreferencesAppSynchronize("com.apple.dock" as CFString)
        return CFPreferencesGetAppBooleanValue("trash-full" as CFString, "com.apple.dock" as CFString, nil)
    }

    /// We have just changed it ourselves. Apple's Dock may need a moment to notice.
    func trashChanged(isFull: Bool) {
        trashIsFull = isFull
        scheduleUpdate()
        pollSoon()
    }

    private func pollSoon() {
        soon?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.poll() }
        soon = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }

    // MARK: Tiles

    private func appsChanged() {
        readApps()
        scheduleUpdate()
        if ProcessInfo.processInfo.systemUptime - lastPoll > 2 { poll() }
    }

    /// Moving, resizing and renaming windows changes nothing in the bar. But a
    /// chat or mailbox that is read gets another title, and soon another badge.
    /// The badge itself is announced nowhere.
    private func windowsChanged() {
        // Each window has a button with its title.
        if taskbar != nil, preferences.showsTitles { scheduleUpdate() }
        let titles = engine.windows.filter { badges[AppIdentity.key(bundleID: $0.bundleID, url: nil, fallback: "")] != nil }.map { $0.id + $0.title }.sorted()
        if titles != badgedTitles {
            badgedTitles = titles
            pollSoon()
        }
        let pids = Set(engine.windows.map(\.pid))
        guard pids != windowed else { return }
        windowed = pids
        appsChanged()
    }

    private var style: BarStyle { .with(preferences.style) }

    private func readApps() {
        let before = running
        defer { rememberRecent(before) }
        let listed = NSWorkspace.shared.runningApplications, pids = Set(listed.map(\.processIdentifier))
        starting = starting.filter { !pids.contains($0.key) && !$0.value.isTerminated }
        let apps = (listed + starting.values).filter { $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier > 0 }
        followPolicies(of: apps)
        running = apps
            .sorted { ($0.launchDate ?? .distantPast, $0.processIdentifier) < ($1.launchDate ?? .distantPast, $1.processIdentifier) }
            .map { RunningApp(pid: $0.processIdentifier, bundleID: $0.bundleIdentifier ?? "", url: $0.bundleURL ?? $0.executableURL,
                              name: $0.localizedName ?? "") }
    }

    private func followPolicies(of apps: [NSRunningApplication]) {
        let pids = Set(apps.map(\.processIdentifier))
        for (pid, old) in policies where !pids.contains(pid) {
            old.token.invalidate()
            policies[pid] = nil
        }
        for app in apps where policies[app.processIdentifier] == nil {
            let token = app.observe(\.activationPolicy) { [weak self] _, _ in DispatchQueue.main.async { self?.appsChanged() } }
            policies[app.processIdentifier] = (app, token)
        }
    }

    /// Only for styles that show them. Otherwise nothing is remembered.
    private func rememberRecent(_ before: [RunningApp]) {
        guard style.showsRecentApps, isStarted else { return }
        let open = Set(running.map(\.key))
        let recent = DockTiles.recentApps(preferences.recentApps, quit: before.filter { !open.contains($0.key) }, pins: preferences.pins)
        if recent != preferences.recentApps { preferences.recentApps = recent }
    }

    private func scheduleUpdate() {
        guard !updatePending else { return }
        updatePending = true
        DispatchQueue.main.async { [weak self] in
            self?.updatePending = false
            self?.update()
        }
    }

    private struct Place: Equatable { var id: CGDirectDisplayID; var base: CGRect; var area: CGRect; var scale: CGFloat }
    /// Everything a bar's picture depends on. Nothing is drawn while it stays the same.
    private struct Shown: Equatable {
        var tiles: [DockTile]
        var places: [Place]
        var trashIsFull: Bool
        var icons: [String: CustomIcons.Entry]
        var look: [String]
    }
    private var shown: Shown?

    private func update() {
        guard isStarted else { return }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let known = Set(running.map(\.pid))
        let pinned = Set(preferences.pins.filter { $0.kind == .app }.map(\.appKey))
        peek.settings = preferences.peek
        var built = style.arrange(DockTiles.build(pins: preferences.pins, widgets: preferences.shownWidgets,
                                running: running.filter { preferences.showsRunning || pinned.contains($0.key) },
                                recent: recent.filter(known.contains), front: front, badges: badges,
                                recentApps: style.showsRecentApps && preferences.showsRunning ? preferences.recentApps : []))
        if taskbar != nil, preferences.showsTitles { built = TaskbarTiles.perWindow(built, windows: engine.windows) }
        startShortcut.set(taskbar != nil && preferences.startShortcut) { [weak self] in self?.toggleStart() }
        for index in built.indices where !built[index].isRunning && built[index].pin.map({ gone.contains($0.id) }) == true { built[index].isMissing = true }
        if built != tiles { tiles = built }
        // Never next to Apple's Dock, unless the user wants both.
        let showsBar = TestPlacement.isActive || takeover.state.showsOurs
        let screens = BarDisplays.shown(all: preferences.allDisplays, chosen: preferences.display)
        let places = !showsBar ? [] : screens.map(place)
        let p = preferences
        let next = Shown(tiles: tiles, places: places, trashIsFull: trashIsFull, icons: TileIcons.shared.custom.entries,
                         look: [p.style.rawValue, p.widgetStyle.rawValue, "\(LiveCenter.shared.need)", p.material.rawValue, p.tint, edge.rawValue]
                         + [p.iconSize, p.spacing, p.edgeGap, p.roundness].map { "\($0)" } + ["\(p.look)"]
                         + [p.showsMarks, p.showsBadges, p.autoHide, p.keepsWindowsClear, hidesAppleDock].map { "\($0)" }
                         + (taskbar == nil ? [] : ["\(p.taskbarScale)", "\(p.showsSearch)", "\(p.startsLeft)", "\(p.showsTitles)", TrayClock.tooltip(.distantPast) + TrayClock.time(.distantPast)]))
        guard next != shown else { return }
        shown = next

        for (place, screen) in zip(places, screens) {
            (bars[place.id] ?? addBar(place.id, on: screen))
                .show(tiles, on: screen, base: place.base, area: place.area, edge: edge, preferences: preferences, trashIsFull: trashIsFull)
        }
        for id in Set(bars.keys).subtracting(places.map(\.id)) { bars.removeValue(forKey: id)?.close() }
        // It listens for news from now on.
        if preferences.shownWidgets.contains(.live) { live.follow() }
        reserveSpace()
        if taskbar != nil, let bar = bars.values.first?.view { prepareStart(for: bar) }
        minimizeButton.refreshSoon()
        retargetPreview()
        moveLabel()
    }

    /// A taskbar lies at the bottom.
    var edge: DockEdge { TestPlacement.edge ?? (taskbar == nil ? preferences.edge : .bottom) }

    private func addBar(_ id: CGDirectDisplayID, on screen: NSScreen) -> BarWindow {
        let bar = BarWindow(screen: screen, actions: self)
        bar.staysOpen = { [weak self, weak bar] in
            guard let self, let bar else { return false }
            return self.menuTile?.bar === bar.view || (self.peek.isVisible && self.previewBar === bar.view) || self.popover.isVisible || self.live.isVisible
        }
        bar.isAway = fullScreen.displays.contains(id)
        bars[id] = bar
        return bar
    }

    /// The bar sits on the screen's own edge while Apple's Dock hides, and next
    /// to Apple's Dock when the user keeps both.
    private func place(_ screen: NSScreen) -> Place {
        let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        let base = TestPlacement.adjust(hidesAppleDock || TestPlacement.isActive ? screen.frame : screen.visibleFrame)
        var area = base
        area.size.height = min(base.maxY, screen.visibleFrame.maxY) - base.minY
        return Place(id: id, base: base, area: area, scale: screen.backingScaleFactor)
    }

    private func reserveSpace() {
        let reserves = preferences.keepsWindowsClear && !preferences.autoHide
        fitter.zones = !reserves ? [] : bars.values.compactMap { bar in
            guard let layout = bar.layout else { return nil }
            var full = layout.screen
            full.size.height = min(full.maxY, bar.screen.visibleFrame.maxY) - full.minY
            return WindowSpace.Zone(screen: ScreenSpace.flip(bar.screen.frame), full: ScreenSpace.flip(full),
                                     usable: ScreenSpace.flip(layout.usable(in: full)), edge: layout.edge)
        }
        guard hidesAppleDock else { return }
        if reserves, let main = NSScreen.screens.first, let layout = bars[place(main).id]?.layout {
            strip?.claim(ScreenSpace.flip(layout.claim), edge: layout.edge, screen: ScreenSpace.flip(main.frame))
        } else {
            strip?.claim(nil, edge: .bottom, screen: ScreenSpace.flip(NSScreen.screens.first?.frame ?? .zero))
        }
    }

    // MARK: Launching

    private func launchBegan(_ app: NSRunningApplication) {
        guard app.activationPolicy == .regular else { return }
        beginBounce(Self.tileID(app))
        // An app that isn't kept in the bar appears when it starts, not when it is ready.
        let pid = app.processIdentifier
        starting[pid] = app
        appsChanged()
        // One that never gets there must not leave a tile behind.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            if self?.starting.removeValue(forKey: pid) != nil { self?.appsChanged() }
        }
    }

    func beginBounce(_ id: DockTile.ID) {
        launching[id]?.cancel()
        let timeout = DispatchWorkItem { [weak self] in self?.endBounce(id) }
        launching[id] = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
        bars.values.forEach { $0.view.setBouncing(id, true) }
    }

    func expect(_ pid: pid_t, of tile: DockTile) {
        let now = ProcessInfo.processInfo.systemUptime
        clicked = clicked.filter { now - $0.value.time < 3 }
        clicked[pid] = (tile, now)
    }

    /// The click came while the app was on its way out. It asked for the app, so
    /// it gets it, unless the user has pressed something since, such as ⌘Q.
    private func appQuit(_ pid: pid_t) {
        guard let (tile, time) = clicked.removeValue(forKey: pid) else { return }
        let since = ProcessInfo.processInfo.systemUptime - time
        let pressed = [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].map {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
        }.min() ?? 0
        guard since < 2, pressed >= since, !tile.pids.contains(where: { $0 != pid && engine.app($0)?.isTerminated == false }) else { return }
        launch(tile)
    }

    func endBounce(_ id: DockTile.ID) {
        guard let timeout = launching.removeValue(forKey: id) else { return }
        timeout.cancel()
        if !calling.values.contains(id) { bars.values.forEach { $0.view.setBouncing(id, false) } }
    }

    /// One jump for an app that wants to be noticed. One that insists goes on
    /// until it is brought forward or takes it back.
    private func attentionChanged(_ pid: pid_t, wants: Bool) {
        if !wants {
            guard let id = calling.removeValue(forKey: pid), launching[id] == nil, !calling.values.contains(id) else { return }
            return bars.values.forEach { $0.view.setBouncing(id, false) }
        }
        guard let tile = tiles.first(where: { $0.pids.contains(pid) }), !tile.isActive || tile.pids.count > 1 else { return }
        calling[pid] = tile.id
        bars.values.forEach { $0.view.setBouncing(tile.id, true) }
        if preferences.bounces { bars.values.forEach { $0.visit(for: 3) } }
        pollSoon() // most often a message, and a new badge with it
    }

    /// Where a minimized window goes: behind its app's icon, on its own screen if there is a bar.
    private func landing(for window: WindowInfo) -> WindowFlights.Landing? {
        guard let tile = tiles.first(where: { $0.window == window.id }) ?? tiles.first(where: { $0.pids.contains(window.pid) }) else { return nil }
        let frame = ScreenSpace.flip(window.frame)
        func share(_ bar: BarWindow) -> CGFloat {
            let common = bar.screen.frame.intersection(frame)
            return common.isNull ? 0 : common.width * common.height
        }
        guard let bar = bars.values.max(by: { share($0) < share($1) }), !bar.isAway, let icon = bar.icon(of: tile.id) else { return nil }
        return .init(icon: icon.insetBy(dx: icon.width * 0.12, dy: icon.height * 0.12), edge: edge,
                     face: flights.taste().effect == .morph ? face(of: tile, at: icon, scale: bar.screen.backingScaleFactor, bar.view.effectiveAppearance) : nil)
    }

    private func face(of tile: DockTile, at frame: CGRect, scale: CGFloat, _ appearance: NSAppearance) -> FlightIcon? {
        let icons = TileIcons.shared
        // A copy, because it is drawn on another thread.
        let image = icons.current(for: tile, trashIsFull: false, appearance: appearance)?.copy() as? NSImage
        return icons.picture(for: tile, side: frame.width, scale: scale, trashIsFull: false, appearance: appearance).map {
            // Only for this one flight, so it isn't kept.
            FlightIcon(frame: frame, picture: $0) { image.flatMap { TileIcons.render($0, side: 512, scale: 1, appearance: appearance) } }
        }
    }

    // MARK: Previews and highlights

    func windows(of tile: DockTile) -> [WindowInfo] { tile.isRunning ? engine.windows(of: Set(tile.pids)) : [] }

    /// The windows a preview of this tile shows.
    func previewed(_ tile: DockTile) -> [WindowInfo] {
        guard tile.kind == .app, preferences.showsPreviews, !preferences.ignoredApps.contains(tile.iconKey),
              BarStyle.with(preferences.style).hasPreviews else { return [] }
        return windows(of: tile).filter { preferences.previewsMinimized || !$0.isMinimized }
    }

    func hasPreview(_ tile: DockTile) -> Bool { !previewed(tile).isEmpty }

    func screen(of bar: BarView) -> NSScreen { bars.values.first { $0.view === bar }?.screen ?? NSScreen.screens[0] }

    func previewTarget(_ tile: DockTile, in bar: BarView) -> PeekTarget? {
        guard let anchor = bar.anchor(of: tile.id) else { return nil }
        let side: PeekEdge = switch edge {
        case .bottom: .bottom
        case .left: .left
        case .right: .right
        }
        return PeekTarget(key: tile.id, title: tile.name, icon: bar.picture(of: tile), pids: Set(tile.pids),
                          anchor: anchor, edge: side, screen: screen(of: bar))
    }

    /// The bar moved or an app gained an instance while its preview is open.
    private func retargetPreview() {
        guard peek.isVisible, let key = peek.target?.key, let bar = previewBar else { return }
        guard let tile = tiles.first(where: { $0.id == key }), tile.isRunning else { return peek.dismiss() }
        if let target = previewTarget(tile, in: bar) { peek.refresh(target) }
    }

    func updateHeld() {
        for bar in bars.values {
            let view = bar.view
            view.menuHeld = menuTile?.bar === view ? menuTile?.id : nil
            view.held = popover.isVisible ? popover.owner
                : previewBar === view ? peek.target?.key : nil
        }
    }

    func recheckHiding() { bars.values.forEach { $0.pointerMoved() } }
}

/// `BETTERDOCK_TEST=bottom:110` puts the bar 110 points above that edge and leaves
/// Apple's Dock alone, so a test build never gets in anyone's way.
enum TestPlacement {
    #if DEBUG
    /// The only folder whose apps and files a test build may launch, switch,
    /// resize, hide, quit or move.
    private static let sandbox = ProcessInfo.processInfo.environment["BETTERDOCK_SANDBOX"]
    static var isTest: Bool { isActive || sandbox != nil }
    static func mayTouch(_ url: URL?) -> Bool {
        guard isActive || sandbox != nil else { return true }
        guard let sandbox, !sandbox.isEmpty, let url else { return false }
        return url.resolvingSymlinksInPath().path.hasPrefix(URL(fileURLWithPath: sandbox).resolvingSymlinksInPath().path + "/")
    }
    private static let parts = ProcessInfo.processInfo.environment["BETTERDOCK_TEST"]?.split(separator: ":").map(String.init)
    static let isActive = parts != nil
    static let edge = parts?.first.flatMap(DockEdge.init)
    static func adjust(_ base: CGRect) -> CGRect {
        guard let parts, parts.count > 1, let raise = Double(parts[1]) else { return base }
        var base = base
        switch edge ?? .bottom {
        case .bottom: base.origin.y += raise; base.size.height -= raise
        case .left: base.origin.x += raise; base.size.width -= raise
        case .right: base.size.width -= raise
        }
        return base
    }
    #else
    static let isTest = false
    static func mayTouch(_ url: URL?) -> Bool { true }
    static let isActive = false
    static let edge: DockEdge? = nil
    static func adjust(_ base: CGRect) -> CGRect { base }
    #endif
}
