import SwiftUI

/// The cover, the song, and the three buttons one needs all day.
struct MediaTile: View {
    @ObservedObject private var media = NowPlaying.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { size, side in
            let playback = media.playback
            ZStack(alignment: .topLeading) {
                let inset = look.form == .tall ? 0.09 : 0.1, left = look.form == .tall ? 0.09 : 0.04, cover = 1 - inset * 2
                CoverPicture(artwork: media.artwork, side: side * cover).offset(x: side * left, y: side * inset)
                    .shadow(color: .black.opacity(0.28), radius: side * 0.03, y: side * 0.02)
                if look.form != .tall {
                    let width = look.form == .wide ? 1.52 : 0.9
                    VStack(alignment: .leading, spacing: side * 0.02) {
                        FadingLine(text: playback?.track.title ?? "Nothing playing", size: side * 0.225, weight: .semibold, room: side * width)
                        if let detail = playback?.track.artist ?? media.target?.name { FadingLine(text: detail, size: side * 0.195, weight: .medium, room: side * width).foregroundStyle(.secondary) }
                    }
                        .frame(width: side * width, height: side * (showsTime ? 0.68 : cover), alignment: .leading)
                        .offset(x: side * 1.0, y: side * inset)
                    if showsTime, let playback { SongProgress(playback: playback, width: side * width, height: side * 0.05).offset(x: side * 1.0, y: side * 0.82) }
                }
                ForEach(CardButton.all(.media, look.form, in: size), id: \.action) { button in
                    CardKey(button: button) { glyph(button.action, side) }
                        .opacity(media.target == nil ? 0.35 : 1)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .watches(media).watches(VolumeMonitor.shared)
    }

    private var showsTime: Bool { look.form == .wide && media.playback?.track.length != nil && media.playback?.position != nil }

    @ViewBuilder private func glyph(_ action: CardAction, _ side: CGFloat) -> some View {
        switch action {
        case .player(.previous): Image(systemName: "backward.fill").font(.system(size: side * 0.175))
        case .player(.next): Image(systemName: "forward.fill").font(.system(size: side * 0.175))
        default: Image(systemName: media.playback?.isPlaying == true ? "pause.fill" : "play.fill").font(.system(size: side * 0.27))
        }
    }
}

/// The cover, or a quiet note where there is none.
private struct CoverPicture: View {
    var artwork: CGImage?
    var side: CGFloat

    var body: some View {
        ZStack {
            if let artwork {
                Image(decorative: artwork, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                Color.primary.opacity(0.1)
                Image(systemName: "music.note").font(.system(size: side * 0.42, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.16, style: .continuous))
    }
}

/// Moves on only when it would look different: for a song of four minutes about
/// every two seconds.
struct SongProgress: View {
    var playback: Playback
    var width: CGFloat
    var height: CGFloat
    @Environment(\.displayScale) private var scale

    static func step(_ length: TimeInterval, width: CGFloat, scale: CGFloat) -> TimeInterval { max(1, length / Double(max(1, width * scale))) }

    var body: some View {
        let length = playback.track.length ?? 1
        if playback.isPlaying {
            TimelineView(.periodic(from: playback.asOf, by: Self.step(length, width: width, scale: scale))) { bar(playback.position(at: $0.date) ?? 0, length) }
        } else { bar(playback.position(at: Date()) ?? 0, length) }
    }

    private func bar(_ position: TimeInterval, _ length: TimeInterval) -> some View {
        Capsule().fill(Color.primary.opacity(0.18)).frame(width: width, height: height)
            .overlay(alignment: .leading) { Capsule().fill(Color.primary.opacity(0.85)).frame(width: max(height, width * min(1, position / length)), height: height) }
    }
}
