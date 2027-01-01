import AppKit

/// The two players macOS lets other apps follow and control.
enum Player: String, CaseIterable {
    case music, spotify

    var name: String { self == .music ? "Music" : "Spotify" }
    var bundleID: String { self == .music ? "com.apple.Music" : "com.spotify.client" }
    /// Sent to everyone whenever something starts, stops or changes.
    var notification: Notification.Name {
        Notification.Name(self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged")
    }
    var pid: pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.processIdentifier }
    var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }
}

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    /// Seconds.
    var length: TimeInterval?
}

/// What a player is doing.
struct Playback: Equatable {
    var player: Player
    var track: Track
    var isPlaying: Bool
    /// Where the track was at `asOf`. nil when the player didn't say.
    var position: TimeInterval?
    var asOf: Date

    func position(at date: Date) -> TimeInterval? {
        guard let position else { return nil }
        let now = isPlaying ? position + max(0, date.timeIntervalSince(asOf)) : position
        return min(track.length ?? .infinity, now)
    }

    /// From the player's own notification. nil when nothing is loaded any more.
    init?(_ player: Player, info: [AnyHashable: Any], at now: Date) {
        guard let title = info["Name"] as? String, !title.isEmpty,
              let state = info["Player State"] as? String, state != "Stopped" else { return nil }
        // Both give milliseconds, Music as "Total Time".
        let length = (info["Total Time"] as? NSNumber ?? info["Duration"] as? NSNumber)?.doubleValue
        self.player = player
        track = Track(title: title, artist: info["Artist"] as? String ?? "", album: info["Album"] as? String ?? "",
                      length: length.flatMap { $0 > 0 ? $0 / 1000 : nil })
        isPlaying = state == "Playing"
        position = (info["Playback Position"] as? NSNumber)?.doubleValue
        asOf = now
    }

    init(player: Player, track: Track, isPlaying: Bool, position: TimeInterval?, asOf: Date) {
        (self.player, self.track, self.isPlaying, self.position, self.asOf) = (player, track, isPlaying, position, asOf)
    }
}
