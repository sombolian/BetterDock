import SwiftUI

struct MediaTile: View {
    @ObservedObject private var media = NowPlaying.shared

    var body: some View {
        Group {
            if let artwork = media.artwork, let playback = media.playback {
                IconPlate(.black) { side in
                    Image(decorative: artwork, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                        .frame(width: side, height: side)
                        .overlay {
                            if !playback.isPlaying {
                                Color.black.opacity(0.4)
                                Image(systemName: "pause.fill").font(.system(size: side * 0.38)).foregroundStyle(.white)
                            }
                        }
                }
            } else {
                IconPlate(LinearGradient(colors: [Color(rgb: 0xFF5A74), Color(rgb: 0xF5203F)], startPoint: .top, endPoint: .bottom)) { side in
                    Image(systemName: media.playback == nil ? "music.note" : media.playback?.isPlaying == true ? "waveform" : "pause.fill")
                        .font(.system(size: side * 0.5, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }
        .watches(media)
    }
}
