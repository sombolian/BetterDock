import AppKit
import SwiftUI

/// Widgets as cards: their sizes, their place in the bar, and the buttons on them.
@main struct CardTests {
    static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), area = CGRect(x: 0, y: 0, width: 1512, height: 949)

    static func main() {
        _ = NSApplication.shared
        buttons()
        layout()
        room()
        sides()
        taskbar()
        styles()
        gauge()
        plates()
        mouse()
        week()
        words()
        tint()
        inside()
        slowPlayer()
        print("Card tests passed")
    }

    static func tiles(_ apps: Int, _ widgets: [DockWidget]) -> [DockTile] {
        DockTiles.build(pins: [AppleLayout.finder] + (1..<apps).map { DockPin(kind: .app, name: "a\($0)", bundleID: "a\($0)") } + [DockPin(id: "f", kind: .folder, name: "Papers", url: URL(fileURLWithPath: "/tmp"))],
                        widgets: widgets, running: [])
    }

    static func bar(_ tiles: [DockTile], _ edge: DockEdge = .bottom, style: BarStyle.ID = .mac, icon: CGFloat = 53) -> BarLayout {
        BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: screen, area: area, edge: edge, style: .with(style), options: .init(iconSize: icon))
    }

    /// Every button lies on its card, none on another one, and none is too small to hit.
    static func buttons() {
        for style in WidgetStyle.allCases {
            for widget in DockWidget.allCases {
                for form in [CardForm.wide, .narrow, .tall] {
                    let size = CardSize.size(widget, form, style, side: 50), all = CardButton.all(widget, form, style, in: size)
                    for (index, button) in all.enumerated() {
                        precondition(CGRect(origin: .zero, size: size).contains(button.frame), "\(style) \(widget) \(form): \(button)")
                        precondition(button.frame.width >= 13 && button.frame.height >= 9, "too small: \(style) \(widget) \(form) \(button.frame)")
                        for other in all[(index + 1)...] { precondition(button.frame.insetBy(dx: 0.01, dy: 0.01).intersects(other.frame) == false, "\(style) \(widget) \(form)") }
                    }
                    precondition(Set(all.map(\.action)).count == all.count)
                    precondition(CardSize.length(widget, .narrow, style) <= CardSize.length(widget, .wide, style), "\(style) \(widget)")
                }
            }
            func keys(_ widget: DockWidget, _ form: CardForm) -> [CardButton] { CardButton.all(widget, form, style, in: CardSize.size(widget, form, style, side: 50)) }
            precondition(keys(.media, .wide).map(\.action) == [.player(.previous), .player(.toggle), .player(.next)])
            // One row of keys as big as they can be, and where there is less room fewer of them. Never a grid of tiny ones.
            let wide = keys(.controls, .wide), narrow = keys(.controls, .narrow), tall = keys(.controls, .tall)
            precondition(wide.count == 4 && narrow.count == 3 && tall.count == 3)
            precondition(Set((wide + narrow).map { ($0.frame.midY * 100).rounded() }).count == 1 && Set(tall.map { ($0.frame.midX * 100).rounded() }).count == 1, "in one row")
            for key in wide + narrow + tall { precondition(abs(key.frame.width - wide[0].frame.width) < 0.01 && key.frame.width >= 50 * 0.74 - 0.01, "\(style): \(key.frame)") }
        }
    }

    /// The three styles in one bar each.
    static func styles() {
        let all = tiles(4, [.live, .activity, .controls])
        let song = LiveNeed.song(title: "Paper Lanterns", artist: "The Night Ferries", hasCompany: false)
        func bar(_ style: WidgetStyle, _ tiles: [DockTile], brief: Bool = false) -> BarLayout {
            BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: screen, area: area, edge: .bottom, style: .with(.mac), options: .init(widgetStyle: style, live: brief ? .time : song))
        }
        let solid = bar(.tiles, all)
        for id in ["widget:live", "widget:activity", "widget:controls"] { precondition(abs(solid.slot(id)!.icon.height - 53 * 0.805) <= 0.5, "as high as what one sees of an icon") }
        precondition(abs(solid.slot("widget:activity")!.icon.width - solid.slot("widget:activity")!.icon.height) <= 1, "and the gauge as wide")
        // Without a song the live card needs less room, and nothing else changes for it.
        for style in WidgetStyle.allCases {
            let long = bar(style, all), brief = bar(style, all, brief: true)
            precondition(long.metrics.form(of: .live) == .wide && brief.metrics.form(of: .live) == .narrow && brief.metrics.form(of: .controls) == .wide && brief.metrics.icon == 53)
            precondition(brief.slot("widget:live")!.icon.width < long.slot("widget:live")!.icon.width - 30 && brief.slot("widget:controls")!.icon.size == long.slot("widget:controls")!.icon.size)
        }
        // As wide as its words, up to a point.
        for style in WidgetStyle.allCases {
            func length(_ title: String, _ artist: String = "", company: Bool = false) -> CGFloat { LiveNeed.song(title: title, artist: artist, hasCompany: company).length(.wide, style) }
            precondition(length("Salt") < length("Paper Lanterns") && length("Salt", "The Night Ferries") > length("Salt"))
            precondition(length(String(repeating: "Long ", count: 20)) <= CardSize.length(.live, .wide, style) + 0.001, "never wider than the longest it was made for")
            for need in [LiveNeed.time, .timer, .song(title: "Salt", artist: "", hasCompany: false)] { precondition(need.length(.narrow, style) <= CardSize.length(.live, .narrow, style) + 0.001, "\(style) \(need)") }
        }
        let track = Track(title: "Salt", artist: "Ferries", album: "")
        precondition(LiveNeed([.time], track) == .time && LiveNeed([.clockTimer, .time], nil) == .timer && LiveNeed([.music, .time], track) == .song(title: "Salt", artist: "Ferries", hasCompany: false)
            && LiveNeed([.timer, .music, .time], track) == .song(title: "Salt", artist: "Ferries", hasCompany: true))
        // What one sees between two widgets is what one sees between two icons, also with more space between all tiles.
        for spacing in [0.0, 6] {
            let layout = BarLayout(tiles: all.map { ($0.id, $0.kind) }, screen: screen, area: area, edge: .bottom, style: .with(.mac), options: .init(spacing: spacing, widgetStyle: .tiles, live: .time))
            let apps = layout.slots.filter { if case .app = $0.kind { true } else { false } }, icons = apps[1].icon.midX - apps[0].icon.midX - 53 * 0.805
            let cards = layout.slot("widget:activity")!.icon.minX - layout.slot("widget:live")!.icon.maxX
            precondition(abs(icons - cards - 1.5) <= 1, "\(icons) and \(cards)")
        }
        precondition(WidgetStyle.single.shown(of: [.media, .live, .clock]) == [.live] && WidgetStyle.single.shown(of: [.clock]).isEmpty && WidgetStyle.tiles.shown(of: [.media, .live]) == [.media, .live])

        let name = "betterdock.tests.\(UUID().uuidString)", store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        let preferences = DockPreferences(store: store)
        precondition(preferences.widgetStyle == .glass, "the one everybody begins with")
        preferences.widgets = [.activity, .controls]
        preferences.choose(.single)
        precondition(preferences.shownWidgets == [.live] && preferences.widgets == [.live, .activity, .controls], "it has to be there, and the others are only put away")
        precondition(DockPreferences(store: store).widgetStyle == .single, "saved")
        preferences.choose(.glass)
        precondition(preferences.shownWidgets == [.live, .activity, .controls])
        let menu = WidgetMenu.styles(preferences).submenu!
        precondition(menu.items.map(\.title) == WidgetStyle.allCases.map(\.title) && menu.items.filter { $0.state == .on }.map(\.title) == [WidgetStyle.glass.title])
    }

    /// What lights up under the pointer is never smaller than what is on it, and looks as it does behind an icon.
    static func plates() {
        let layout = BarLayout(tiles: tiles(4, [.live, .activity, .clock]).map { ($0.id, $0.kind) }, screen: screen, area: area, edge: .bottom, style: .with(.mac), options: .init(widgetStyle: .glass, live: .time))
        for widget in DockWidget.allCases {
            for form in [CardForm.wide, .narrow, .tall] {
                let size = CardSize.size(widget, form, .glass, side: layout.metrics.card), plate = WidgetHost.plate(widget, form, in: CGRect(origin: .zero, size: size))
                let across = form == .tall ? plate.width : plate.height, along = form == .tall ? plate.height : plate.width
                precondition(abs(across - layout.metrics.plate) < 0.5, "\(widget) \(form): as high as behind an icon, \(across)")
                // The biggest thing on any of them is as high as an icon, and the ring is as wide, too.
                let ring = layout.metrics.card * CardText.picture, content = max(widget == .activity ? ring : 0, form == .tall ? size.height : size.width)
                precondition(along >= content + 7, "\(widget) \(form) sticks out: \(along) around \(content)")
            }
        }
        let gauge = layout.slot("widget:activity")!.icon, lit = WidgetHost.plate(.activity, .wide, in: gauge)
        precondition(abs(lit.width - lit.height) < 1.5, "square around the ring: \(lit.size)")
        for id in ["widget:live", "widget:clock"] { precondition(!lit.intersects(layout.slot(id)!.icon), "and not on its neighbours") }
    }

    /// The round gauge: a ring that is as long as the Mac is busy.
    static func gauge() {
        precondition(LoadGauge.level(0.3) == 0 && LoadGauge.level(0.7) == 1 && LoadGauge.level(0.95) == 2)
        let dial = LoadGauge.Dial(), color = NSColor.green.cgColor
        dial.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        dial.layoutSubtreeIfNeeded()
        precondition(dial.arc.strokeEnd == 0)
        for (percent, end) in [(0, 0.0), (15, 0.15), (100, 1), (140, 1), (-3, 0)] {
            dial.show(percent, color, track: color, line: 4)
            precondition(abs(dial.arc.strokeEnd - end) < 0.001 && (dial.arc.opacity > 0) == (percent > 0), "\(percent)")
        }
        let box = dial.arc.path!.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
        precondition(CGRect(x: 0, y: 0, width: 40, height: 40).insetBy(dx: -0.01, dy: -0.01).contains(box) && box.width > 39, "\(box)")
        precondition(box.minY > 4, "open at the bottom, where the name is")
    }

    static func layout() {
        let all = tiles(4, [.media, .clock, .controls]), layout = bar(all)
        precondition(layout.metrics.cardForm == .wide && layout.slots.map(\.id).contains(DockTiles.widgetsEnd))
        var end = layout.bar.minX + layout.metrics.padding
        for slot in layout.slots {
            precondition(abs(slot.frame.minX - end) < 0.01, "slots touch, so there is no dead gap")
            end = slot.frame.maxX
            guard case .widget(let widget) = slot.kind else { continue }
            let size = CardSize.size(widget, .wide, .tiles, side: layout.metrics.card)
            precondition(abs(slot.icon.width - size.width) <= 0.5 && abs(slot.icon.height - size.height) <= 0.5, "\(slot.icon)")
            precondition(slot.frame.contains(slot.icon) && abs(slot.icon.midX - slot.frame.midX) <= 0.5 && abs(slot.icon.midY - layout.bar.midY) <= 0.5)
            precondition(slot.icon.height < layout.bar.height - 12, "a card keeps air above and below")
        }
        precondition(abs(layout.bar.maxX - end - layout.metrics.padding) < 0.01)
        precondition(layout.slot("widget:media")!.icon.width > 3 * layout.metrics.icon, "wide, and nothing like an app")
        // Without widgets everything is as it was.
        precondition(!bar(tiles(4, [])).slots.contains { $0.id == DockTiles.widgetsEnd })
    }

    /// Cards get shorter before icons get smaller.
    static func room() {
        let widgets: [DockWidget] = [.live, .media, .controls]
        var short: [Set<DockWidget>] = []
        for apps in 4...40 {
            let layout = bar(tiles(apps, widgets))
            precondition(layout.bar.width <= area.width - 9, "\(apps) apps: \(layout.bar.width)")
            if layout.metrics.short.count < widgets.count { precondition(layout.metrics.icon == 53, "icons are smaller although cards are wide") }
            if short.last != layout.metrics.short { short.append(layout.metrics.short) }
            for slot in layout.slots {
                guard case .widget(let widget) = slot.kind else { continue }
                let size = CardSize.size(widget, layout.metrics.form(of: widget), .tiles, side: layout.metrics.card)
                precondition(abs(slot.icon.width - size.width) <= 0.5, "every card has the place its form needs")
            }
        }
        precondition(short == [[], [.controls], [.controls, .media], [.controls, .media, .live]], "one after the other: \(short)")
        precondition(Set(CardSize.yielding) == Set(DockWidget.allCases) && CardSize.yielding.count == DockWidget.allCases.count)
        precondition(bar(tiles(40, widgets)).metrics.icon < 53)
    }

    static func sides() {
        for edge in [DockEdge.left, .right] {
            let layout = bar(tiles(5, DockWidget.allCases.filter { $0 != .shortcuts && $0 != .notes }), edge)
            for slot in layout.slots { precondition(layout.bar.insetBy(dx: 2, dy: 0).contains(slot.icon), "a card is no wider than the bar: \(slot.id)") }
            precondition(layout.metrics.cardForm == .tall)
        }
    }

    static func taskbar() {
        for style in [BarStyle.ID.windows11, .windows10] {
            let layout = bar(tiles(6, [.live, .weather, .controls]), style: style, icon: BarStyle.with(style).taskbar!.icon)
            precondition(!layout.slots.contains { $0.id == DockTiles.widgetsEnd }, "Windows has no line there")
            for slot in layout.slots where !slot.isHidden { precondition(slot.icon.isEmpty || layout.bar.contains(slot.icon), "\(style) \(slot.id) \(slot.icon)") }
        }
    }

    // MARK: Mouse

    private final class Actions: BarActions {
        var clicked: [String] = []
        func press(_ tile: DockTile) {}
        func click(_ tile: DockTile, in bar: BarView, flags: NSEvent.ModifierFlags) { clicked.append(tile.name) }
        func newInstance(_ tile: DockTile) {}
        func showMenu(for tile: DockTile?, in bar: BarView, event: NSEvent?) {}
        func pointer(on tile: DockTile?, in bar: BarView) {}
        func drop(_ urls: [URL], on tile: DockTile, allowed: NSDragOperation) -> NSDragOperation { [] }
        func open(_ urls: [URL], with tile: DockTile, copies: Bool) {}
        func springOpen(_ tile: DockTile, in bar: BarView) {}
        func insert(_ urls: [URL], before pin: String?, appSide: Bool) {}
        func move(_ tile: DockTile, before next: DockTile?) {}
        func remove(_ tile: DockTile) {}
        func canRemove(_ tile: DockTile) -> Bool { true }
        func place(_ divider: DockPin, before pin: String?, behind: Bool) {}
    }

    /// Real mouse events through the real view: a button takes its click, the rest of the card opens the panel.
    static func mouse() {
        let all = tiles(4, [.timer, .clock]), layout = bar(all), actions = Actions()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1512, height: 200), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = BarView(frame: CGRect(x: 0, y: 0, width: 1512, height: 200))
        view.actions = actions
        window.contentView = view
        window.setFrameOrigin(.zero)
        view.pointer = { CGPoint(x: -99, y: -99) }
        view.show(all, layout: layout, origin: .zero, preferences: DockPreferences(store: nil), trashIsFull: false, animated: false)
        func send(_ type: NSEvent.EventType, _ point: CGPoint, _ count: Int = 1) {
            let local = window.convertPoint(fromScreen: point)
            let event = NSEvent.mouseEvent(with: type, location: local, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
            switch type { case .leftMouseDown: view.mouseDown(with: event); case .leftMouseDragged: view.mouseDragged(with: event); default: view.mouseUp(with: event) }
        }
        let card = layout.slot("widget:timer")!.icon, key = CardButton.all(.timer, .wide, .tiles, in: card.size)[0].frame
        let button = CGPoint(x: card.minX + key.midX, y: card.maxY - key.midY), words = CGPoint(x: card.minX + 20, y: card.midY)
        TimerCenter.shared.reset()
        send(.leftMouseDown, button); send(.leftMouseUp, button)
        precondition(TimerCenter.shared.countdown.isRunning && actions.clicked.isEmpty, "the button starts the timer and opens nothing")
        send(.leftMouseDown, button, 2); send(.leftMouseUp, button, 2)
        precondition(TimerCenter.shared.countdown.isPaused, "the second click of a quick pair counts as well")
        send(.leftMouseDown, button); send(.leftMouseDragged, CGPoint(x: button.x, y: button.y + 3)); send(.leftMouseUp, words)
        precondition(TimerCenter.shared.countdown.isPaused && actions.clicked.isEmpty, "let go somewhere else, nothing happens")
        send(.leftMouseDown, words); send(.leftMouseUp, words)
        precondition(actions.clicked == ["Timer"], "the rest of the card opens its panel")
        let names = (view.accessibilityChildren() as? [NSAccessibilityElement] ?? []).compactMap { $0.accessibilityLabel() }
        precondition(names.contains("Start timer") && names.contains("Clock"), "VoiceOver finds the button: \(names)")
        TimerCenter.shared.reset()
    }

    // MARK: Contents

    static func week() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        for (first, number) in [(1, "27"), (2, "28")] {
            calendar.firstWeekday = first
            let days = WeekStrip.days(of: calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 23))!, calendar: calendar)
            precondition(days.count == 7 && days[0].number == number && days.filter(\.isToday).map(\.number) == ["1"], "\(days.map(\.number))")
            precondition(days[0].letter == (first == 1 ? "S" : "M"))
        }
        // The week the clocks change in.
        calendar.firstWeekday = 1
        precondition(Set(WeekStrip.days(of: calendar.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 12))!, calendar: calendar).map(\.number)).count == 7)
    }

    static func words() {
        precondition(PowerState(percent: 82, isPluggedIn: false, minutes: 312).brief == "5 h 12 min left")
        precondition(PowerState(percent: 82, isCharging: true, isPluggedIn: true, minutes: 40).brief == "40 min to full")
        precondition(PowerState(percent: 100, isPluggedIn: true).brief == "Charged" && PowerState(percent: 80, isPluggedIn: true).brief == "Plugged in")
        precondition(SongProgress.step(214, width: 70, scale: 2) > 1.5 && SongProgress.step(20, width: 70, scale: 2) == 1, "a line moves only when one can see it")
    }

    /// Answers like Spotify: for a while after a command it still says what was before.
    final class SlowPlayer: NSObject {
        static let lag: TimeInterval = 0.7
        var isPlaying = true, heard: [String] = []
        private var old = true, changed = Date.distantPast
        /// Says the right thing at first, then once more what was before, and then the right thing for good.
        var wavers = false
        var answer: Bool {
            let time = -changed.timeIntervalSinceNow
            return wavers ? (time > 0.1 && time < 0.9 ? old : isPlaying) : time < Self.lag ? old : isPlaying
        }

        @objc func get(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
            let object = event.paramDescriptor(forKeyword: keyDirectObject)?.coerce(toDescriptorType: DescType(typeAERecord))
            let name = object?.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue ?? 0
            let value: NSAppleEventDescriptor = name == PlayerLink.code("pPlS") ? NSAppleEventDescriptor(enumCode: PlayerLink.code(answer ? "kPSP" : "kPSp"))
                : name == PlayerLink.code("pnam") ? NSAppleEventDescriptor(string: "Song") : NSAppleEventDescriptor(double: 10)
            reply.setParam(value, forKeyword: keyDirectObject)
        }

        private func become(_ new: Bool) { (old, changed, isPlaying) = (answer, Date(), new) }
        @objc func play(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) { heard.append("play"); become(true) }
        @objc func pause(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) { heard.append("pause"); become(false) }
        @objc func toggle(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) { heard.append("toggle"); become(!isPlaying) }
    }

    /// The button in the preview never jumps back to what it was.
    static func slowPlayer() {
        let player = SlowPlayer(), manager = NSAppleEventManager.shared()
        manager.setEventHandler(player, andSelector: #selector(SlowPlayer.get), forEventClass: PlayerLink.code("core"), andEventID: PlayerLink.code("getd"))
        for (code, act) in [("Play", #selector(SlowPlayer.play)), ("Paus", #selector(SlowPlayer.pause)), ("PlPs", #selector(SlowPlayer.toggle))] {
            manager.setEventHandler(player, andSelector: act, forEventClass: PlayerLink.code("spfy"), andEventID: PlayerLink.code(code))
        }
        let real = PlayerLink.address
        PlayerLink.address = { $0 == .spotify ? .currentProcess() : nil }
        defer { PlayerLink.address = real }
        func wait(_ seconds: Double, _ each: () -> Void = {}) {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)); each() }
        }
        let preview = PreviewPlayer(), id = Player.spotify.bundleID
        func shows() -> Bool { preview.transport(for: id)!.isPlaying }
        func press() { preview.transport(for: id)!.act(.toggle) }
        preview.watch(id)
        wait(0.6)
        precondition(shows(), "it knows that music plays")
        for wanted in [false, true, false] {
            press()
            precondition(shows() == wanted, "at once")
            wait(1.5) { precondition(shows() == wanted, "an old answer turned the button back") }
            precondition(player.isPlaying == wanted, "and the player does the same")
        }
        // What the user saw with Spotify: the announcement is right, and after it comes an old answer, or an old announcement.
        func announce(_ isPlaying: Bool) {
            let note = Notification(name: Player.spotify.notification, userInfo: ["Name": "Song", "Player State": isPlaying ? "Playing" : "Paused", "Playback Position": 10])
            preview.heard(note); music.heard(note)
        }
        let music = NowPlaying()
        for wavers in [true, false] {
            player.wavers = wavers
            for wanted in [true, false, true, false] {
                press()
                wait(0.12); announce(wanted)
                wait(0.25) { precondition(shows() == wanted, "an old answer after the right one, wavers: \(wavers)") }
                announce(!wanted)
                wait(1.6) { precondition(shows() == wanted, "an old announcement after the right one") }
                precondition(player.isPlaying == wanted)
                wait(0.7)
                precondition(shows() == wanted)
            }
        }
        // The same with the button of the live card, which goes by another way.
        for wavers in [true, false] {
            player.wavers = wavers
            for wanted in [true, false, true, false] {
                music.send(.toggle)
                precondition(music.playback?.isPlaying == wanted, "at once")
                wait(0.12); announce(wanted)
                wait(0.25) { precondition(music.playback?.isPlaying == wanted, "the live card: an old answer, wavers: \(wavers)") }
                announce(!wanted)
                wait(2.3) { precondition(music.playback?.isPlaying == wanted, "the live card: an old announcement") }
                precondition(player.isPlaying == wanted)
            }
        }
        // Nobody pressed anything, and the last announcement was an old one. It finds out by itself.
        player.wavers = false
        announce(true)
        precondition(shows())
        wait(1.2)
        precondition(!shows() && music.playback?.isPlaying == false, "it never stays wrong")
        // Three quick ones: the last one counts, for both.
        press(); wait(0.1); press(); wait(0.1); press()
        wait(3.5) { precondition(shows()) }
        precondition(player.isPlaying && shows() && !player.heard.contains("toggle"), "\(player.heard)")
        // Somebody pauses in the player itself.
        player.isPlaying = false
        preview.watch(nil); preview.watch(id); wait(0.6)
        precondition(!shows(), "without a wish the player is right at once")
        // A player that has nothing to play has the last word.
        precondition(PlayerWish(true).believes(true) && !PlayerWish(true).believes(false) && PlayerWish(true, at: Date(timeIntervalSinceNow: -3)).believes(false))
        preview.watch(nil)
    }

    /// What a card has to say fits on it, in every shape and with everything that can go on.
    static func inside() {
        NotePad.shared.text = "Something rather long to remember that never fits on one line of a card"
        for (dark, style) in [(NSAppearance.Name.darkAqua, WidgetStyle.tiles), (.aqua, .tiles), (.darkAqua, .glass), (.aqua, .glass)] {
            for activities in [[LiveActivity.time], [.timer, .time], [.time, .timer]] { LiveCenter.shared.pretend(activities)
                for widget in activities == [.time] ? DockWidget.allCases : [.live] { for form in [CardForm.wide, .narrow, .tall] {
                    let size = CardSize.size(widget, form, style, side: 50), margin: CGFloat = 24
                    let root = NSView(frame: CGRect(x: 0, y: 0, width: size.width + margin * 2, height: size.height + margin * 2))
                    root.appearance = NSAppearance(named: dark)
                    let host = WidgetHost(widget, look: CardLook(form: form, style: style))
                    host.frame = CGRect(x: margin, y: margin, width: size.width, height: size.height)
                    root.addSubview(host)
                    root.layoutSubtreeIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                    guard let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { preconditionFailure() }
                    root.cacheDisplay(in: root.bounds, to: bitmap)
                    let scale = CGFloat(bitmap.pixelsWide) / root.bounds.width, edge = Int((margin - (style == .tiles || widget == .activity ? 3 : 1)) * scale) // A tile has a little shadow, and the open ring may reach into the gap.
                    var drawn = false
                    for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) { for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
                        let alpha = bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0
                        let isOutside = x < edge || y < edge || x >= bitmap.pixelsWide - edge || y >= bitmap.pixelsHigh - edge
                        if isOutside { precondition(alpha < 0.02, "\(style) \(widget) \(form) draws outside its card at \(x), \(y)") } else if alpha > 0.1 { drawn = true }
                    } }
                    precondition(drawn, "\(widget) \(form) is empty")
                } }
            }
        }
    }

    static func tint() {
        func picture(_ colors: [NSColor]) -> CGImage {
            NSImage(size: NSSize(width: 60, height: 60), flipped: false) { rect in
                for (index, color) in colors.enumerated() { color.setFill(); NSRect(x: rect.width / CGFloat(colors.count) * CGFloat(index), y: 0, width: rect.width / CGFloat(colors.count), height: 60).fill() }
                return true
            }.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        }
        func read(_ color: Color) -> NSColor { NSColor(color).usingColorSpace(.sRGB)! }
        let red = read(Artwork.tint(of: picture([.black, NSColor(srgbRed: 0.5, green: 0.05, blue: 0.05, alpha: 1), .white])))
        precondition(red.redComponent > 0.9 && red.redComponent > red.blueComponent + 0.3, "a dark red cover gives a red one can see on black: \(red)")
        let grey = read(Artwork.tint(of: picture([.black, NSColor(white: 0.5, alpha: 1), .white])))
        precondition(grey.saturationComponent < 0.05 && grey.brightnessComponent > 0.95, "no colour is made up: \(grey)")
    }
}
