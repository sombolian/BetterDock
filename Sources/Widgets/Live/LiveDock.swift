import AppKit
import Combine

/// Brings the live card, the bar and the pointer together.
final class LiveControl {
    private let stage = LiveStage()
    private let center = LiveCenter.shared
    private var sinks = Set<AnyCancellable>()
    private var wait: DispatchWorkItem?
    /// Where the card is, as long as there is one that can be seen.
    private let home: (BarView?) -> LiveStage.Home?
    private weak var bar: BarView?
    /// Runs only while something is open. See `look`.
    private var watch: Timer?
    private var leftAt: TimeInterval?
    /// Where the pointer was when the shapes last changed. They may have moved away from
    /// under it, which is no reason to close on someone who has just clicked there.
    private var still: CGPoint?
    private var scroll = (sum: CGFloat(0), last: TimeInterval(0), turn: TimeInterval(0))
    /// Replaced in tests.
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    /// Nothing else stands in the bar, so the big shape has everything.
    var hasHub: () -> Bool = { false }

    /// A pointer on its way along the bar opens nothing.
    static let rest: TimeInterval = 0.16
    /// It may leave for a moment without closing anything.
    static let patience: TimeInterval = 0.2

    init(home: @escaping (BarView?) -> LiveStage.Home?) {
        self.home = home
        stage.onScroll = { [weak self] in self?.scroll($0) }
        center.$shown.removeDuplicates { $0?.id == $1?.id }.receive(on: DispatchQueue.main).sink { [weak self] in self?.tell($0) }.store(in: &sinks)
        center.dismissed.sink { [weak self] in self?.close() }.store(in: &sinks)
        // Something began or ended while it is open.
        center.$activities.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in if self?.isOpen == true { self?.open() } }.store(in: &sinks)
    }

    var isVisible: Bool { stage.isVisible }
    /// Grown because the user pointed at it, not for news.
    private var isOpen: Bool { if case .open = stage.contents.first { true } else { false } }

    func pointerEntered(_ bar: BarView) {
        self.bar = bar
        // It can be clicked, so it stays and nothing grows over it.
        if !isOpen, stage.contents.isEmpty, center.hold(true) { return }
        if !isOpen { after(Self.rest) { [weak self] in self?.open() } }
    }

    /// Before it has opened. Afterwards `look` decides.
    func pointerLeft() {
        if !isOpen { wait?.cancel() }
        if center.isHeld { _ = center.hold(false) }
    }

    /// Opens at once.
    func click(_ bar: BarView) {
        self.bar = bar
        wait?.cancel()
        if stage.contents.isEmpty, let action = center.takeAction() { return act(action) }
        open()
    }

    /// Replaced in tests.
    var act: (LiveMoment.Action) -> Void = {
        switch $0 {
        case .reveal(let file): NSWorkspace.shared.activateFileViewerSelecting([file])
        case .open(let place): NSWorkspace.shared.open(place)
        }
    }

    /// Two fingers on the card turn to what else goes on, one step for each movement.
    func scroll(_ amount: CGFloat, at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if now - scroll.last > 0.25 || now - scroll.turn < 0.35 { scroll.sum = 0 }
        scroll.last = now
        guard now - scroll.turn >= 0.35 else { return }
        scroll.sum += amount
        guard abs(scroll.sum) > 14 else { return }
        center.turn(scroll.sum > 0 ? 1 : -1)
        scroll.turn = now
        if isOpen { open() }
    }

    /// The bar has changed. The card may be gone, or somewhere else.
    func follow() {
        guard stage.isVisible else { return }
        if home(bar) == nil && home(nil) == nil { close(animated: false) }
    }

    func close(animated: Bool = true) {
        wait?.cancel()
        watch?.invalidate()
        (watch, leftAt, still) = (nil, nil, nil)
        // The bar may have moved in the meantime.
        stage.close(to: home(bar) ?? home(nil), animated: animated)
    }

    private func open() {
        guard let home = home(bar) ?? home(nil) else { return }
        center.endMoments()
        still = isOpen ? pointer() : nil
        stage.show(LiveContent.stack(center.main, center.activities, hasHub: hasHub()), from: home)
        beginWatching()
    }

    private func tell(_ shown: LiveCenter.Shown?) {
        if let shown {
            guard WidgetOptions.shared.growsForMoments, !isOpen, let home = home(nil) else { return }
            wait?.cancel()
            stage.show([.news(shown)], from: home)
            beginWatching()
        } else if !isOpen, !stage.contents.isEmpty { close() }
    }

    // MARK: Pointer

    /// Asks where the pointer is instead of waiting to be told that it left: such a
    /// message gets lost when a shape changes under it, and the card would stay open.
    private func beginWatching() {
        leftAt = nil
        guard watch == nil else { return }
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in self?.look() }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        watch = timer
    }

    private func look(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard !stage.contents.isEmpty else { watch?.invalidate(); watch = nil; return }
        let point = pointer()
        if !isOpen {
            // Whoever points at the news wants to know more.
            guard stage.isOnShape(point), case .news(let shown) = stage.contents.first else { leftAt = nil; return }
            if let since = leftAt { if now - since >= Self.rest { if let item = shown.moment.activity { center.turn(to: item) }; open() } } else { leftAt = now }
            return
        }
        // Held down, it may be dragging something of ours.
        if let place = still {
            if hypot(point.x - place.x, point.y - place.y) < 3 { leftAt = nil; return }
            still = nil
        }
        if stage.holds(point) || NSEvent.pressedMouseButtons != 0 { leftAt = nil; return }
        guard let since = leftAt else { leftAt = now; return }
        if now - since >= Self.patience { close() }
    }

    private func after(_ delay: TimeInterval, _ act: @escaping () -> Void) {
        wait?.cancel()
        let work = DispatchWorkItem(block: act)
        wait = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

extension DockController {
    static let liveTile = "widget:" + DockWidget.live.rawValue

    /// - bar: the one the pointer is on. nil: any that can be seen, for news.
    func liveHome(_ bar: BarView?) -> LiveStage.Home? {
        let windows = bars.values.filter { !$0.isAway && $0.isRevealed }
        guard let window = windows.first(where: { $0.view === bar }) ?? (bar == nil ? windows.first { $0.screen == NSScreen.main } ?? windows.first : nil),
              taskbar == nil || window.view.layout?.slot(Self.liveTile)?.isHidden == false,
              let layout = window.view.layout, let pill = layout.slot(Self.liveTile)?.icon else { return nil }
        let edge = switch layout.edge { case .bottom: layout.bar.maxY; case .left: layout.bar.maxX; case .right: layout.bar.minX }
        return .init(pill: pill, barEdge: edge, edge: layout.edge, screen: screen(of: window.view).visibleFrame.union(layout.bar)) { [weak view = window.view] in
            view?.setGhost(Self.liveTile, $0)
        }
    }
}
