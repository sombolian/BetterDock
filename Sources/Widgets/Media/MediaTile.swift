import SwiftUI

/// The cover, the song, and the three buttons one needs all day.
struct MediaTile: View {
    @ObservedObject private var media = NowPlaying.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { size, side in
            let playback = media.playback
            ZStack(alignment: .topLeading) {
                let inset = look.form == .tall ? 0.16 : 0.155, cover = 1 - inset * 2
                CoverPicture(artwork: media.artwork, side: side * cover).offset(x: side * inset, y: side * inset)
                if look.form != .tall {
                    let width = look.form == .wide ? 1.42 : 1.04
                    CardWords(title: playback?.track.title ?? "Nothing playing", detail: playback?.track.artist ?? media.target?.name, side: side, size: 0.19, detailSize: 0.16)
                        .frame(width: side * width, height: side * (showsTime ? 0.62 : cover), alignment: .leading)
                        .offset(x: side * 0.95, y: side * inset)
                    if showsTime, let playback { SongProgress(playback: playback, width: side * width, height: side * 0.036).offset(x: side * 0.95, y: side * 0.8) }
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
        case .player(.previous): Image(systemName: "chevron.backward").font(.system(size: side * 0.15, weight: .semibold))
        case .player(.next): Image(systemName: "chevron.forward").font(.system(size: side * 0.15, weight: .semibold))
        default: Image(systemName: media.playback?.isPlaying == true ? "pause.fill" : "play.fill").font(.system(size: side * 0.19))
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
