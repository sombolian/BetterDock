import Foundation

/// What the user has just asked a player for. For a moment the player still answers
/// with what was before, and such an answer must not undo the button.
struct PlayerWish {
    static let patience: TimeInterval = 2
    /// When to ask again after an answer nobody believed.
    static let pause: TimeInterval = 0.35

    var isPlaying: Bool
    var until: Date

    init(_ isPlaying: Bool, at now: Date = Date()) { (self.isPlaying, until) = (isPlaying, now.addingTimeInterval(Self.patience)) }

    /// In the end the player is right, for example when it has nothing to play.
    func believes(_ answer: Bool, at now: Date = Date()) -> Bool { answer == isPlaying || now >= until }
}
