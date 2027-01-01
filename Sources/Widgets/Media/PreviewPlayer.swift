import AppKit

/// The buttons under the previews of Music and Spotify, the two players that let
/// other apps control them. Asks a player only while its preview is open.
final class PreviewPlayer: NSObject {
    private struct Known { var isPlaying = false; var isRefused = false }

    private var known: [Player: Known] = [:]
    private var wishes: [Player: PlayerWish] = [:]
    private var watched: Player?
    private var next: DispatchWorkItem?
    private let queue = DispatchQueue(label: "betterdock.preview-player", qos: .userInitiated)
    /// Something else is playing or not any more.
    var onChange: () -> Void = {}

    static func player(_ bundleID: String) -> Player? { Player.allCases.first { $0.bundleID == bundleID } }

    /// What goes under the preview of this app. nil for nearly all of them.
    func transport(for bundleID: String) -> PeekTransport? {
        guard let player = Self.player(bundleID), known[player]?.isRefused != true else { return nil }
        return PeekTransport(isPlaying: known[player]?.isPlaying ?? (NowPlaying.shared.playback.map { $0.player == player && $0.isPlaying } ?? false)) { [weak self] in
            self?.send([.previous: .previous, .toggle: .toggle, .next: .next][$0]!, to: player)
        }
    }

    /// The app whose preview is open. nil once it is closed.
    func watch(_ bundleID: String?) {
        let player = bundleID.flatMap(Self.player)
        guard player != watched else { return }
        let center = DistributedNotificationCenter.default()
        center.removeObserver(self)
        watched = player
        guard let player else { return }
        center.addObserver(self, selector: #selector(heard), name: player.notification, object: nil, suspensionBehavior: .deliverImmediately)
        look(at: player)
    }

    @objc func heard(_ note: Notification) {
        guard let player = watched, player.notification == note.name else { return }
        take(Playback(player, info: note.userInfo ?? [:], at: Date())?.isPlaying == true, from: player)
        if wishes[player] == nil { lookSoon(at: player, PlayerWish.check) }
    }

    /// Everything a player says goes through here.
    private func take(_ isPlaying: Bool, from player: Player) {
        if let wish = wishes[player] {
            guard wish.believes(isPlaying) else { return lookSoon(at: player, PlayerWish.pause) }
            if wish.isOver() { wishes[player] = nil } else { lookSoon(at: player, wish.rest()) }
        }
        update(player) { $0.isPlaying = isPlaying }
    }

    private func update(_ player: Player, _ change: (inout Known) -> Void) {
        let old = known[player]
        var new = old ?? Known()
        change(&new)
        known[player] = new
        if old?.isPlaying != new.isPlaying || old?.isRefused != new.isRefused { onChange() }
    }

    private func lookSoon(at player: Player, _ delay: TimeInterval) {
        next?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.look(at: player) }
        next = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func look(at player: Player) {
        #if DEBUG
        if TestSamples.isActive { return }
        #endif
        queue.async { [weak self] in
            guard let link = PlayerLink(player) else { return }
            let permission = link.permission(asking: false), isPlaying = permission == .granted ? (try? link.playback()).map { $0?.isPlaying == true } : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.update(player) { $0.isRefused = permission == .denied }
                if let isPlaying { self.take(isPlaying, from: player) }
            }
        }
    }

    private func send(_ command: PlayerLink.Command, to player: Player) {
        var command = command
        // The button answers at once, and asks for exactly what it shows.
        if command == .toggle, let now = known[player]?.isPlaying {
            command = now ? .pause : .play
            wishes[player] = PlayerWish(!now)
            update(player) { $0.isPlaying = !now }
        } else { wishes[player] = nil }
        #if DEBUG
        if TestSamples.isActive { return }
        #endif
        queue.async { [weak self] in
            guard let link = PlayerLink(player) else { return }
            // The first time macOS asks the user, who has just pressed a button of this player.
            if link.permission(asking: true) == .granted { try? link.send(command) }
            DispatchQueue.main.async { self?.lookSoon(at: player, 0.2) }
        }
    }
}
