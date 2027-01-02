import AppKit
import UniformTypeIdentifiers

/// What the bar's tiles do when they are pointed at, clicked and dropped on.
extension DockController: BarActions {
    // MARK: Pointer

    func pointer(on tile: DockTile?, in bar: BarView) {
        if tile?.kind == .widget(.live), !popover.isVisible {
            label.hide()
            peek.pointerLeft()
            return live.pointerEntered(bar)
        }
        live.pointerLeft()
        guard let tile, !popover.isVisible || popover.owner != tile.id else {
            label.hide()
            return peek.pointerLeft()
        }
        if hasPreview(tile), let target = previewTarget(tile, in: bar) {
            label.hide()
            if clickedPreview != tile.id { clickedPreview = nil }
            return peek.pointerEntered(target)
        }
        peek.pointerLeft()
        // A card says itself what it is.
        guard preferences.showsNames, !tile.isWidget, let frame = bar.anchor(of: tile.id) else { return label.hide() }
        named = (tile.id, bar)
        label.show(tile.name, above: frame, edge: edge, on: screen(of: bar), appearance: bar.appearance)
    }

    /// The bar was rearranged while a name is showing. It stays with its tile, or goes with it.
    func moveLabel() {
        guard label.isVisible, let (id, bar) = named else { return }
        guard let tile = tiles.first(where: { $0.id == id }), let frame = bar.anchor(of: id) else { return label.hide() }
        label.show(tile.name, above: frame, edge: edge, on: screen(of: bar), appearance: bar.appearance)
    }

    /// Turns the live card to what else goes on, and the volume over the music.
    func scroll(_ event: NSEvent, on tile: DockTile, in bar: BarView) {
        let amount = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8
        switch tile.kind {
        case .widget(.live): live.scroll(amount)
        case .widget(.media):
            let volume = VolumeMonitor.shared
            guard let level = volume.state.level, let frame = bar.anchor(of: tile.id) else { return }
            let new = min(1, max(0, level + Float(amount) * (event.isDirectionInvertedFromDevice ? -1 : 1) / 250))
            volume.set(new)
            label.show("Volume \(Int((new * 100).rounded()))%", above: frame, edge: edge, on: screen(of: bar), appearance: bar.appearance)
            volumeLabel?.cancel()
            let hide = DispatchWorkItem { [weak self] in self?.label.hide() }
            volumeLabel = hide
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: hide)
        default: break
        }
    }

    // MARK: Clicks

    /// With a single window there is no doubt which one a click moves.
    func press(_ tile: DockTile) {
        let windows = windows(of: tile)
        guard tile.kind == .app, windows.count == 1, let window = windows.first else { return }
        let isFront = NSWorkspace.shared.frontmostApplication?.processIdentifier == window.pid
        if window.isMinimized || isFront && preferences.minimizesOnClick { flights.prepare(window) }
    }

    func click(_ tile: DockTile, in bar: BarView, flags: NSEvent.ModifierFlags) {
        label.hide()
        if peek.takeHighlighted() { return }
        // The bar may be a moment behind. The controller is not.
        let tile = tiles.first { $0.id == tile.id } ?? tile
        let wasOpen = popover.owner == tile.id
        popover.close()
        if tile.kind == .app {
            if !tile.isRunning, location(of: tile) == nil { return offerRemoval(of: tile, in: bar) }
            switch ClickModifier(flags) {
            case .none: return clickApp(tile, in: bar)
            case .newInstance: return newInstance(tile)
            case .reveal: return reveal(tile)
            case .hidesPrevious: return clickApp(tile, hidingOthers: false)
            case .hidesOthers: return clickApp(tile, hidingOthers: true)
            }
        }
        peek.dismiss()
        if wasOpen { return }
        switch tile.kind {
        case .widget(.live): live.click(bar)
        case .widget(let widget): open(widget, tile: tile, in: bar)
        case .trash: NSWorkspace.shared.open(Self.trash)
        case .launcher: openFolder(tile, in: bar)
        case .stack: openFolder(tile, in: bar)
        case .website: if let url = tile.url, !NSWorkspace.shared.open(url) { NSSound.beep() }
        case .folder, .file:
            whenFound(tile, in: bar) { [weak self] tile in
                guard let url = tile.url else { return }
                if flags.contains(.command) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                else if tile.kind == .folder { self?.openFolder(tile, in: bar) }
                else if !NSWorkspace.shared.open(url) { NSSound.beep() }
            }
        default: break
        }
    }

    /// It can have been renamed or thrown away a moment ago. Looks where it is now.
    private func whenFound(_ tile: DockTile, in bar: BarView, then act: @escaping (DockTile) -> Void) {
        guard let pin = tile.pin else { return act(tile) }
        DispatchQueue.global(qos: .userInitiated).async { [weak self, weak bar] in
            let finding = KeptItems.look(for: [pin])
            DispatchQueue.main.async {
                guard let self, let bar else { return }
                self.took(finding, asked: [pin])
                guard finding.gone.isEmpty else { return self.offerRemoval(of: tile, in: bar) }
                var tile = tile
                tile.pin = finding.pins[0]
                tile.url = finding.pins[0].url
                tile.name = finding.pins[0].name
                act(tile)
            }
        }
    }

    private func offerRemoval(of tile: DockTile, in bar: BarView) {
        guard tile.pin != nil else { return NSSound.beep() }
        present(missingMenu(tile), for: tile, in: bar)
    }

    /// - desktopHasFocus: nil as long as Finder hasn't been asked.
    private func clickApp(_ tile: DockTile, in bar: BarView, desktopHasFocus: Bool? = nil) {
        guard TestPlacement.mayTouch(tile.url) else { return }
        if flights.clicked(tile.pids) { return peek.dismiss() }
        let last = lastClick.flatMap { ProcessInfo.processInfo.systemUptime - $0.time < 0.8 && preferences.clicksWithoutWaiting ? $0 : nil }
        let opened = last?.isOpening == true ? last : nil, minimized = last?.isOpening == false ? last : nil
        let front = opened?.pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
        let isFront = front.map(tile.pids.contains) ?? false
        if let front, isFront, tile.bundleID == AppIdentity.finder, desktopHasFocus == nil {
            return DispatchQueue.global(qos: .userInteractive).async { [weak self, weak bar] in
                let answer = FinderStart.desktopHasFocus(front)
                DispatchQueue.main.async { if let bar { self?.clickApp(tile, in: bar, desktopHasFocus: answer) } }
            }
        }
        let windows = windows(of: tile), isOpen = peek.isVisible && peek.target?.key == tile.id
        let isBehind = isFront && (desktopHasFocus == true || isCovered(ClickAction.recent(windows), of: tile))
        let action = (last == nil ? taskbarClick(tile, isOpen: isOpen, front: front, isBehind: isBehind) : nil) ?? ClickAction.decide(
            pids: tile.pids, windows: windows, previewed: previewed(tile).count, front: front,
            preview: !isOpen ? .closed : clickedPreview == tile.id ? .byClick : .byHovering, minimizes: preferences.minimizesOnClick,
            isBehind: isBehind, justOpened: opened?.window, justMinimized: minimized?.window)
        // Another window can still be picked from a preview that is open already.
        let keepsPreview = if case .focus = action { isOpen && windows.count > 1 } else { action == .showPreview }
        if !keepsPreview { peek.dismiss() }
        switch action {
        case .launch: launch(tile)
        case .activate(let pid): activate(pid, of: tile)
        case .focus(let id): perform(.focus, id, of: tile)
        case .minimize(let id): perform(.minimize, id, of: tile)
        case .showPreview:
            clickedPreview = tile.id
            if !isOpen, let target = previewTarget(tile, in: bar) { peek.showNow(target) }
        case .closePreview: break
        }
    }

    private func isCovered(_ window: WindowInfo?, of tile: DockTile) -> Bool {
        guard let window else { return false }
        let others = engine.windows.filter { !tile.pids.contains($0.pid) && $0.isOnCurrentSpace && !$0.isMinimized && !$0.isHidden }
        return ClickAction.isCovered(window, order: WindowServer.onScreen().filter { $0.layer == 0 }.map { ($0.id, $0.frame) },
                                     others: Set(others.map(\.windowID)))
    }

    /// ⌥ hides the app the user comes from, ⌥⌘ every other one. Only once the
    /// new one is there: hiding first would bring some third app forward.
    private func clickApp(_ tile: DockTile, hidingOthers: Bool) {
        guard TestPlacement.mayTouch(tile.url) else { return }
        peek.dismiss()
        let previous = NSWorkspace.shared.frontmostApplication
        let hide = { [weak self] in
            if hidingOthers { self?.hideOthers(tile) }
            else if let previous, !tile.pids.contains(previous.processIdentifier), TestPlacement.mayTouch(previous.bundleURL) { previous.hide() }
        }
        if let pid = tile.pids.first { activate(pid, of: tile, then: hide) } else { launch(tile, then: hide) }
    }

    /// An app that quits at this very moment is opened again. A click never ends in nothing.
    private func activate(_ pid: pid_t, of tile: DockTile, then done: @escaping () -> Void = {}) {
        expect(pid, of: tile)
        engine.activate(pid: pid) { [weak self] worked in
            guard let self else { return }
            if !worked || self.engine.app(pid)?.isTerminated != false { self.launch(tile, then: done) } else { done() }
        }
    }

    /// Something dragged is being held over a running app. One window comes
    /// forward. Several are shown, and holding over one of those brings that one.
    /// A folder opens in Finder, where it can be dropped on anything inside.
    func springOpen(_ tile: DockTile, in bar: BarView) {
        if tile.kind == .folder {
            guard let url = tile.url, TestPlacement.mayTouch(url) else { return }
            label.hide()
            popover.close()
            NSWorkspace.shared.open(url)
            return
        }
        guard let tile = tiles.first(where: { $0.id == tile.id }), let pid = tile.pids.first, TestPlacement.mayTouch(tile.url) else { return }
        label.hide()
        popover.close()
        if let window = tile.window { return perform(.focus, window, of: tile) }
        if previewed(tile).count > 1, let target = previewTarget(tile, in: bar) { peek.showNow(target) } else { activate(pid, of: tile) }
    }

    private func perform(_ command: WindowCommand, _ id: WindowInfo.ID, of tile: DockTile) {
        guard let window = engine.windows.first(where: { $0.id == id }) else { return retry(command, tile) }
        if command == .focus { expect(window.pid, of: tile) }
        lastClick = command == .focus || command == .minimize ? (id, window.pid, command == .focus, ProcessInfo.processInfo.systemUptime) : nil
        let done: (Bool) -> Void = { [weak self] worked in if !worked { self?.retry(command, tile) } }
        if !flights.take(command, window, reports: .atEnd, completion: done) { engine.performNow(command, on: window, completion: done) }
    }

    /// The window is gone. Better the right app than nothing at all. One that
    /// can't be minimized is hidden instead, so that the click still puts it away.
    private func retry(_ command: WindowCommand, _ tile: DockTile) {
        if command == .minimize { tile.pids.first.flatMap(engine.app)?.hide() }
        guard command == .focus else { return }
        if let pid = tile.pids.first(where: { engine.app($0)?.isTerminated == false }) { activate(pid, of: tile) } else { launch(tile) }
    }

    func newInstance(_ tile: DockTile) {
        guard tile.kind == .app else { return }
        label.hide()
        peek.dismiss()
        if taskbar != nil, tile.isRunning { return newWindow(tile) }
        launch(tile, newInstance: true)
    }

    private func location(of tile: DockTile) -> URL? {
        if let url = tile.url, FileManager.default.fileExists(atPath: url.path) { return url }
        guard !tile.bundleID.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: tile.bundleID) else { return nil }
        return KeptItems.isInTrash(url) ? nil : url
    }

    func launch(_ tile: DockTile, opening files: [URL] = [], newInstance: Bool = false, attempt: Int = 0, then finished: @escaping () -> Void = {}) {
        guard let app = location(of: tile) else { NSSound.beep(); return }
        guard TestPlacement.mayTouch(app) else { return }
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = newInstance
        beginBounce(tile.id)
        if FinderStart.needsWindow(bundleID: tile.bundleID, openedFiles: !files.isEmpty) { bouncesUntilWindow = tile.id }
        let done: (NSRunningApplication?, Error?) -> Void = { [weak self] opened, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if LaunchRetry.isWorthIt(attempt: attempt, wasRunning: tile.isRunning, failed: error != nil,
                                         gotQuittingCopy: opened?.isTerminated == true) {
                    return DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        self.launch(tile, opening: files, newInstance: newInstance, attempt: attempt + 1, then: finished)
                    }
                }
                if error == nil { finished() }
                if let opened, error == nil, FinderStart.needsWindow(bundleID: opened.bundleIdentifier, openedFiles: !files.isEmpty) {
                    return self.openFinderWindow(opened, tile: tile)
                }
                self.bouncesUntilWindow = nil
                // If it failed, macOS has already said so, or the user has cancelled.
                self.endBounce(tile.id)
            }
        }
        if files.isEmpty { NSWorkspace.shared.openApplication(at: app, configuration: options, completionHandler: done) }
        else { NSWorkspace.shared.open(files, withApplicationAt: app, configuration: options, completionHandler: done) }
    }

    /// Finder is the one app that starts without a window. The click asked to see
    /// it, so ask Finder for one, the way a second click would. It bounces until
    /// the window is there.
    private func openFinderWindow(_ finder: NSRunningApplication, tile: DockTile) {
        let start = ProcessInfo.processInfo.systemUptime
        var asked = 0
        func look() {
            let windows = engine.windows(of: [finder.processIdentifier]).filter { !$0.isMinimized && $0.isOnCurrentSpace }
            switch FinderStart.step(ready: finder.isFinishedLaunching, hasWindow: !windows.isEmpty, asked: asked,
                                    elapsed: ProcessInfo.processInfo.systemUptime - start, isGone: finder.isTerminated) {
            case .done:
                bouncesUntilWindow = nil
                return endBounce(tile.id)
            case .ask:
                asked += 1
                engine.activate(pid: finder.processIdentifier)
            case .wait: break
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: look)
        }
        look()
    }

    private func reveal(_ tile: DockTile) {
        peek.dismiss()
        if let url = location(of: tile) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    // MARK: Menus

    func showMenu(for tile: DockTile?, in bar: BarView, event: NSEvent?) {
        label.hide()
        peek.dismiss()
        popover.close()
        live.close()
        let tile = tiles.first { $0.id == tile?.id }
        guard let tile, tile.kind == .app, !tile.isMissing else { return present(menu(for: tile), for: tile, in: bar) }
        menuTile = (tile.id, bar)
        let key = tile.iconKey
        guard PermissionCenter.shared.isGranted(.accessibility) else { return presentAppMenu(tile, apple: nil, in: bar) }
        // Apple's menu usually takes 50 ms to read. A slow app gets the standard
        // menu now, and its own items as soon as they are there.
        var open: NSMenu?
        var isShown = false
        let show: ([AppleDockReader.MenuItem]?) -> Void = { [weak self] apple in
            guard let self, !isShown else { return }
            isShown = true
            let menu = NSMenu()
            open = menu
            self.fill(menu, for: tile, apple: apple, in: bar)
            self.present(menu, for: tile, in: bar)
            open = nil
        }
        AppleDockReader.shared.queue.async { [weak self] in
            let apple = AppleDockReader.shared.menu(for: key)
            RunLoop.main.perform(inModes: [.common]) {
                if let open, let apple { self?.fill(open, for: tile, apple: apple, in: bar) } else { show(apple) }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { show(nil) }
    }

    private func presentAppMenu(_ tile: DockTile, apple: [AppleDockReader.MenuItem]?, in bar: BarView) {
        let menu = NSMenu()
        fill(menu, for: tile, apple: apple, in: bar)
        present(menu, for: tile, in: bar)
    }

    private func fill(_ menu: NSMenu, for tile: DockTile, apple: [AppleDockReader.MenuItem]?, in bar: BarView) {
        let app = AppMenu.App(
            isPinned: tile.pin != nil, isRunning: tile.isRunning,
            isHidden: tile.isRunning && tile.pids.allSatisfy { engine.app($0)?.isHidden == true },
            isFinder: tile.bundleID == AppIdentity.finder, isShared: tile.pids.count > 1, hasFile: location(of: tile) != nil,
            windows: windows(of: tile))
        menu.fill(apple.map { AppMenu.build(for: app, from: $0) } ?? AppMenu.build(for: app)) { [weak self] in
            self?.choose($0, tile: tile)
        }
    }

    private func present(_ menu: NSMenu, for tile: DockTile?, in bar: BarView) {
        guard !menu.items.isEmpty else { menuTile = nil; return }
        let point = NSEvent.mouseLocation
        let frame = tile.flatMap { bar.anchor(of: $0.id) } ?? CGRect(x: point.x - 1, y: bar.layout?.bar.minY ?? point.y, width: 2,
                                                                     height: bar.layout?.bar.height ?? 2)
        if let tile { menuTile = (tile.id, bar) }
        menu.open(from: frame, in: bar, edge: edge)
        menuTile = nil
        recheckHiding()
        bar.refreshHover()
    }

    private func choose(_ action: AppMenu.Action, tile: DockTile) {
        let apps = tile.pids.compactMap(engine.app)
        guard TestPlacement.mayTouch(tile.url) || [.keep, .remove].contains(action) else { return }
        switch action {
        case .none: break
        case .focus(let id): perform(.focus, id, of: tile)
        case .apple(let item): AppleDockReader.shared.queue.async { AppleDockReader.shared.choose(item, for: tile.iconKey) }
        case .showAllWindows: AppleDockReader.shared.queue.async { AppleDockReader.shared.showAllWindows(tile.iconKey) }
        case .keep: keep(tile)
        case .remove: remove(tile)
        case .showInFinder: reveal(tile)
        case .open: launch(tile)
        case .hide: apps.forEach { $0.hide() }
        case .show:
            apps.forEach { $0.unhide() }
            if let pid = tile.pids.first { activate(pid, of: tile) } // shown, and in front
        case .hideOthers: hideOthers(tile)
        case .quit: apps.forEach { $0.terminate() }
        case .forceQuit: apps.forEach { $0.forceTerminate() }
        }
    }

    private func hideOthers(_ tile: DockTile) {
        guard !TestPlacement.isTest else { return }
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !tile.pids.contains(app.processIdentifier) {
            app.hide()
        }
    }

    // MARK: Keeping and arranging

    private func keep(_ tile: DockTile) {
        guard tile.pin == nil, let pin = newPin(tile) else { return }
        preferences.pins = DockTiles.place(pin, before: nil, in: preferences.pins)
    }

    private func newPin(_ tile: DockTile) -> DockPin? {
        guard tile.kind == .app, tile.url != nil || !tile.bundleID.isEmpty else { return nil }
        return DockPin(kind: .app, name: tile.name, url: location(of: tile) ?? tile.url, bundleID: tile.bundleID)
    }

    func canRemove(_ tile: DockTile) -> Bool {
        if case .widget = tile.kind { return true }
        return tile.pin != nil && tile.bundleID != AppIdentity.finder
    }

    func remove(_ tile: DockTile) {
        if case .widget(let widget) = tile.kind { preferences.widgets.removeAll { $0 == widget } }
        else if let pin = tile.pin, canRemove(tile) { preferences.pins.removeAll { $0.id == pin.id } }
    }

    func move(_ tile: DockTile, before next: DockTile?) {
        if case .widget(let widget) = tile.kind {
            // Alone it has no other place.
            guard preferences.widgetStyle != .single else { return }
            var widgets = preferences.widgets.filter { $0 != widget }
            let index = if case .widget(let other) = next?.kind { widgets.firstIndex(of: other) } else { nil as Int? }
            widgets.insert(widget, at: index ?? widgets.count)
            preferences.widgets = widgets
        } else if let pin = tile.pin ?? (tiles.contains { $0.id == tile.id } ? newPin(tile) : nil) {
            preferences.pins = DockTiles.place(pin, before: next?.pin?.id, in: preferences.pins)
        }
    }

    func place(_ divider: DockPin, before pin: String?, behind: Bool) {
        var divider = divider
        divider.isBehind = behind
        preferences.pins = DockTiles.place(divider, before: pin, in: preferences.pins)
    }

    // MARK: Files

    private static var trash: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash") }

    func drop(_ urls: [URL], on tile: DockTile, allowed: NSDragOperation) -> NSDragOperation {
        guard !tile.isMissing, accepts(urls, on: tile) else { return [] }
        let disk = tile.kind == .folder ? tile.url.flatMap(Self.disk) : nil
        return DropRule.operation(on: tile.kind, allowed: allowed, isSameDisk: disk != nil && urls.allSatisfy { Self.disk(of: $0) == disk })
    }

    private static func disk(of url: URL) -> NSObject? {
        (try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
    }

    private func accepts(_ urls: [URL], on tile: DockTile) -> Bool {
        switch tile.kind {
        case .app:
            guard let app = location(of: tile) else { return false }
            if tile.bundleID == AppIdentity.finder { return false }
            return urls.allSatisfy { url in
                var opens: DarwinBoolean = false
                return LSCanURLAcceptURL(url as CFURL, app as CFURL, .all, .acceptDefault, &opens) == noErr && opens.boolValue
            }
        case .folder: return tile.url.map { FileTransfer.accepts(urls, into: $0) } ?? false
        case .stack: return true
        case .trash: return urls.allSatisfy(\.isFileURL)
        default: return false
        }
    }

    func open(_ urls: [URL], with tile: DockTile, copies: Bool) {
        guard urls.allSatisfy(TestPlacement.mayTouch) else { return }
        switch tile.kind {
        case .app: launch(tile, opening: urls)
        case .trash: throwAway(urls)
        case .folder: if let folder = tile.url { FileTransfer.bring(urls, into: folder, copies: copies) }
        case .stack:
            guard let index = preferences.pins.firstIndex(where: { $0.id == tile.pin?.id }) else { return }
            for pin in urls.compactMap(DockPin.make) where !preferences.pins[index].children.contains(where: { $0.isSame(as: pin) }) {
                preferences.pins[index].children.append(pin)
            }
        default: break
        }
    }

    /// Disks are ejected, everything else goes in the Trash, as in Apple's Dock.
    private func throwAway(_ urls: [URL]) {
        let disks = urls.filter { (try? $0.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true }
        if !disks.isEmpty {
            DispatchQueue.global(qos: .userInitiated).async {
                for disk in disks where (try? NSWorkspace.shared.unmountAndEjectDevice(at: disk)) == nil {
                    DispatchQueue.main.async { NSSound.beep() } // still in use
                }
            }
        }
        let files = urls.filter { !disks.contains($0) }
        guard !files.isEmpty else { return }
        NSWorkspace.shared.recycle(files) { [weak self] moved, error in
            DispatchQueue.main.async {
                if error != nil { NSSound.beep() }
                if !moved.isEmpty { self?.trashChanged(isFull: true) }
            }
        }
    }

    func insert(_ urls: [URL], before pin: String?, appSide: Bool) {
        for new in urls.compactMap(DockPin.make) where new.isApp == appSide || !appSide {
            let known = preferences.pins.first { $0.isSame(as: new) }
            preferences.pins = DockTiles.place(known ?? new, before: pin, in: preferences.pins)
        }
    }
}
