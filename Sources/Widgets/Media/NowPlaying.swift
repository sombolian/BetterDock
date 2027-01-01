import AppKit
import SwiftUI

/// What Music or Spotify is playing. Listens to what they announce themselves,
/// which needs no permission; asks them directly only once the user allowed it.
final class NowPlaying: LiveSource {
    static let shared = NowPlaying()

    @Published private(set) var playback: Playback?
    @Published private(set) var artwork: CGImage? { didSet { if artwork !== oldValue { tint = artwork.flatMap(Artwork.tint) ?? .white } } }
    /// The cover's colour, bright enough to be seen on black.
    @Published private(set) var tint = Color.white
    /// Whether BetterDock may control the player that runs.
    @Published private(set) var access = PlayerLink.Permission.gone

    private let queue = DispatchQueue(label: "betterdock.now-playing", qos: .userInitiated)
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    /// The track the artwork belongs to.
    private var artworkTrack: Track?
    private var wish: PlayerWish?
    private var next: DispatchWorkItem?

    // MARK: Listening

    override func attach() {
        let distributed = DistributedNotificationCenter.default()
        for player in Player.allCases {
            // An app in the background only hears these when it insists.
            distributed.addObserver(self, selector: #selector(heard), name: player.notification, object: nil,
                                    suspensionBehavior: .deliverImmediately)
        }
        let workspace = NSWorkspace.shared.notificationCenter
        tokens.append((workspace, workspace.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) {
            [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let self, Player.allCases.contains(where: { $0.bundleID == app?.bundleIdentifier }) else { return }
            if app?.bundleIdentifier == self.playback?.player.bundleID { self.show(nil) }
            self.refresh()
        }))
        #if DEBUG
        if TestSamples.isActive, access != .gone { return }
        if TestSamples.isActive { (playback, artwork) = (TestSamples.playback, TestSamples.playback == nil ? nil : TestSamples.cover); access = .granted; return }
        #endif
        refresh()
    }

    override func detach() {
        DistributedNotificationCenter.default().removeObserver(self)
        tokens.forEach { $0.0.removeObserver($0.1) }
        tokens = []
        next?.cancel()
        show(nil)
    }

    @objc func heard(_ note: Notification) {
        guard let player = Player.allCases.first(where: { $0.notification == note.name }) else { return }
        var new = Playback(player, info: note.userInfo ?? [:], at: Date())
        // Stopped is not gone: as long as the player is open, its last song can go on.
        if new == nil, var old = playback, old.player == player, player.pid != nil {
            (old.position, old.asOf, old.isPlaying) = (old.position(at: Date()), Date(), false)
            new = old
        }
        // A paused player must not push away the one that plays.
        if let old = playback, old.player != player, old.isPlaying, new?.isPlaying != true { return }
        take(new)
        // Music's announcement has no position.
        if new?.position == nil || access != .granted { refresh() } else if wish == nil { refreshSoon(PlayerWish.check) }
    }

    /// Everything a player says goes through here.
    private func take(_ new: Playback?) {
        if new?.player != playback?.player { wish = nil }
        guard var new, let wish else { return show(new) }
        if !wish.believes(new.isPlaying) {
            // An old answer. The song may be new all the same.
            new.isPlaying = wish.isPlaying
            refreshSoon(PlayerWish.pause)
        } else if wish.isOver() { self.wish = nil } else { refreshSoon(wish.rest()) }
        show(new)
    }

    private func refreshSoon(_ delay: TimeInterval) {
        next?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        next = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func show(_ new: Playback?) {
        if new != playback { playback = new }
        loadArtwork()
    }

    // MARK: Asking

    /// Reads the player's state if that needs no question to the user.
    func refresh() {
        #if DEBUG
        if TestSamples.isActive { return }
        #endif
        let known = playback?.player, target = target
        queue.async { [weak self] in
            let access = target.flatMap { PlayerLink($0)?.permission(asking: false) } ?? .gone
            DispatchQueue.main.async { if self?.access != access { self?.access = access; self?.loadArtwork() } }
            // The known player first, then whichever one plays.
            let players = Player.allCases.sorted { a, _ in a == known }
            let states = players.compactMap { player -> Playback? in
                guard let link = PlayerLink(player), link.permission(asking: false) == .granted else { return nil }
                return try? link.playback()
            }
            guard let best = states.first(where: \.isPlaying) ?? states.first else { return }
            DispatchQueue.main.async { self?.take(best) }
        }
    }

    /// The player the buttons act on.
    var target: Player? { playback?.player ?? Player.allCases.last { $0.pid != nil } }

    /// The one place where macOS asks the user, and only after a button that says why.
    func allow() {
        guard let player = target else { return }
        queue.async { [weak self] in
            _ = PlayerLink(player)?.permission(asking: true)
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    func send(_ command: PlayerLink.Command) {
        guard let player = target else { return }
        var command = command
        // The button answers at once, and asks for exactly what it shows.
        if command == .toggle, var now = playback {
            command = now.isPlaying ? .pause : .play
            (now.position, now.asOf) = (now.position(at: Date()), Date())
            now.isPlaying.toggle()
            wish = PlayerWish(now.isPlaying)
            playback = now
        } else { wish = nil }
        #if DEBUG
        if TestSamples.isActive { return }
        #endif
        queue.async { [weak self, command] in
            guard let link = PlayerLink(player), link.permission(asking: false) == .granted else { return }
            try? link.send(command)
            // The player needs a moment to change.
            Thread.sleep(forTimeInterval: 0.15)
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    func seek(to position: TimeInterval) {
        guard let player = target, var now = playback else { return }
        (now.position, now.asOf) = (position, Date())
        playback = now
        #if DEBUG
        if TestSamples.isActive { return }
        #endif
        queue.async { [weak self] in
            guard let link = PlayerLink(player), link.permission(asking: false) == .granted else { return }
            try? link.seek(to: position)
            Thread.sleep(forTimeInterval: 0.1)
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    #if DEBUG
    func pretend(_ playback: Playback?, artwork: CGImage? = nil, access: PlayerLink.Permission) {
        (self.playback, self.artwork, artworkTrack, self.access) = (playback, artwork, playback?.track, access)
    }
    #endif

    // MARK: Artwork

    private func loadArtwork() {
        guard let playback else { artwork = nil; artworkTrack = nil; return }
        guard access == .granted else { artwork = nil; artworkTrack = nil; return }
        guard playback.track != artworkTrack else { return }
        let track = playback.track, player = playback.player
        // Songs of one album share a cover. Keep it until the new one is there.
        if track.album != artworkTrack?.album || track.artist != artworkTrack?.artist { artwork = nil }
        artworkTrack = track
        queue.async { [weak self] in
            guard let link = PlayerLink(player), link.permission(asking: false) == .granted else { return }
            let data = player == .music ? link.artwork() : link.artworkAddress().flatMap(Artwork.download)
            let picture = data.flatMap(Artwork.picture)
            DispatchQueue.main.async { if self?.artworkTrack == track { self?.artwork = picture } }
        }
    }
}
