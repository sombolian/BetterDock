import Foundation

/// What the user has just asked a player for. For a moment the player still answers
/// with what was before, and such an answer must not undo the button. It counts until
/// its time is over, also after a right answer: an old one can still come behind it.
struct PlayerWish {
    static let patience: TimeInterval = 2
    /// When to ask again after an answer nobody believed.
    static let pause: TimeInterval = 0.35
    /// Announcements can be old ones too. So long after one the player is asked itself.
    static let check: TimeInterval = 0.5

    var isPlaying: Bool
    var until: Date

    init(_ isPlaying: Bool, at now: Date = Date()) { (self.isPlaying, until) = (isPlaying, now.addingTimeInterval(Self.patience)) }

    /// In the end the player is right, for example when it has nothing to play.
    func isOver(at now: Date = Date()) -> Bool { now >= until }
    /// When to ask for the last time, to be sure.
    func rest(at now: Date = Date()) -> TimeInterval { max(0, until.timeIntervalSince(now)) + 0.05 }

    func believes(_ answer: Bool, at now: Date = Date()) -> Bool { answer == isPlaying || now >= until }
}
