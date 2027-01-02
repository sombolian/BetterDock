import SwiftUI

/// The cover, the song, and the three buttons one needs all day.
struct MediaTile: View {
    @ObservedObject private var media = NowPlaying.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { size, side in
            let playback = media.playback
            ZStack(alignment: .topLeading) {
                // On a tile the cover is its left end.
                let isTile = look.hasTiles, inset = isTile ? 0 : look.form == .tall ? 0.09 : 0.07, left = isTile ? 0 : look.form == .tall ? 0.09 : 0.03, cover = 1 - inset * 2
                let text = isTile ? 1.2 : 1.05
                CoverPicture(artwork: media.artwork, side: side * cover, corners: isTile ? (look.form == .tall ? .top : .left) : .all).offset(x: side * left, y: side * inset)
                    .shadow(color: .black.opacity(isTile ? 0 : 0.28), radius: side * 0.03, y: side * 0.02)
                if look.form == .wide {
                    let width = isTile ? 2 : 1.47
                    VStack(alignment: .leading, spacing: side * 0.02) {
                        FadingLine(text: playback?.track.title ?? "Nothing playing", size: side * (isTile ? 0.265 : 0.225), weight: .semibold, room: side * width)
                        if let detail = playback?.track.artist ?? media.target?.name { FadingLine(text: detail, size: side * (isTile ? 0.225 : 0.195), weight: .medium, room: side * width).foregroundStyle(.secondary) }
                    }
                        .frame(width: side * width, height: side * (showsTime ? (isTile ? 0.76 : 0.72) : cover), alignment: .leading)
                        .offset(x: side * text, y: side * inset)
                    if showsTime, let playback { SongProgress(playback: playback, width: side * width, height: side * 0.05).offset(x: side * text, y: side * (isTile ? 0.78 : 0.84)) }
                }
                ForEach(CardButton.all(.media, look.form, look.style, in: size), id: \.action) { button in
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

struct CoverShape: Shape {
    var radius: CGFloat
    var corners: CoverPicture.Corners

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: corners == .top ? 0 : radius, bottomTrailingRadius: corners == .all ? radius : 0,
                               topTrailingRadius: corners == .left ? 0 : radius, style: .continuous).path(in: rect)
    }
}

/// The cover, or a quiet note where there is none.
struct CoverPicture: View {
    enum Corners { case all, left, top }
    var artwork: CGImage?
    var side: CGFloat
    /// The ones that are round.
    var corners = Corners.all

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
        .clipShape(CoverShape(radius: side * CardSize.tileRadius, corners: corners))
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
