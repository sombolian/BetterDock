import Combine
import SwiftUI

/// What a button on a card does.
enum CardAction: Hashable {
    case player(PlayerLink.Command)
    case timer
    /// By its place on the card.
    case shortcut(Int)
    case control(Int)

    /// False when there is something to explain first. Then the card's panel opens.
    func perform() -> Bool {
        switch self {
        case .player(let command):
            guard NowPlaying.shared.access == .granted else { return false }
            NowPlaying.shared.send(command)
        case .timer:
            let timer = TimerCenter.shared
            if timer.countdown.phase == .done { timer.reset() } else { timer.toggle() }
        case .shortcut(let index):
            guard let name = ShortcutsLibrary.shared.onCard[safe: index] else { return false }
            ShortcutsLibrary.shared.run(name)
        case .control(let index):
            guard let control = WidgetOptions.shared.controls[safe: index] else { return false }
            return control.perform()
        }
        return true
    }

    /// For VoiceOver. nil when there is nothing behind it.
    var name: String? {
        switch self {
        case .player(.toggle): NowPlaying.shared.playback?.isPlaying == true ? "Pause" : "Play"
        case .player(.play): "Play"
        case .player(.pause): "Pause"
        case .player(.next): "Next"
        case .player(.previous): "Previous"
        case .timer:
            switch TimerCenter.shared.countdown.phase { case .running: "Pause timer"; case .done: "Stop"; default: "Start timer" }
        case .shortcut(let index): ShortcutsLibrary.shared.onCard[safe: index]
        case .control(let index): WidgetOptions.shared.controls[safe: index]?.title
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Which of a card's buttons the pointer is on. The bar handles the mouse and says so here.
final class CardTouch: ObservableObject {
    @Published var hovered: CardAction?
    @Published var pressed: CardAction?
}

private struct CardTouchKey: EnvironmentKey { static let defaultValue = CardTouch() }
private struct CardLookKey: EnvironmentKey { static let defaultValue = CardLook() }
private struct GalleryKey: EnvironmentKey { static let defaultValue = false }

/// What a card has to know about the bar it is in.
struct CardLook: Equatable {
    var form = CardForm.wide
    /// Windows' taskbar has no cards, only things that stand in it.
    var isFlat = false
    /// Nobody knows what is behind the bar.
    var isClear = false
    var style = WidgetStyle.tiles
    /// Solid tiles behind the widgets.
    var hasTiles: Bool { style == .tiles && !isFlat }
}

extension EnvironmentValues {
    var cardTouch: CardTouch {
        get { self[CardTouchKey.self] }
        set { self[CardTouchKey.self] = newValue }
    }
    var cardLook: CardLook {
        get { self[CardLookKey.self] }
        set { self[CardLookKey.self] = newValue }
    }
    /// In the settings, where a widget is shown but not used yet.
    var isInGallery: Bool {
        get { self[GalleryKey.self] }
        set { self[GalleryKey.self] = newValue }
    }
}
