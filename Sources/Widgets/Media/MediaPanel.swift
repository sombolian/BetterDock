import AppKit
import SwiftUI

struct MediaPanel: View {
    @ObservedObject private var media = NowPlaying.shared
    @Environment(\.closePanel) private var close

    var body: some View {
        VStack(spacing: 14) {
            if let playback = media.playback {
                HStack(spacing: 14) {
                    cover(playback)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(playback.track.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                        Text(playback.track.artist).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                        Text(playback.track.album).font(.system(size: 12)).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                if let length = playback.track.length, playback.position != nil { progress(playback, length) }
            } else if let player = media.target {
                HStack(spacing: 12) {
                    icon(player).frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(player.name).font(.system(size: 14, weight: .semibold))
                        if media.access == .granted { Text("Nothing is playing").font(.system(size: 13)).foregroundStyle(.secondary) }
                    }
                    Spacer()
                }
            } else {
                Text("Nothing is playing").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 4)
                HStack(spacing: 10) {
                    ForEach(Player.allCases.filter(\.isInstalled), id: \.self) { player in
                        Button("Open \(player.name)") { close(); open(player) }.systemGlassButton()
                    }
                }
            }
            if let player = media.target {
                switch media.access {
                case .granted: controls
                case .unasked: notice(MediaPanel.reason(player), "Allow…") { media.allow() }
                case .denied: notice(MediaPanel.refusal(player), "Open Settings…") { close(); NSWorkspace.shared.open(.privacy("Automation")) }
                case .gone: EmptyView()
                }
            }
        }
        .padding(18)
        .frame(width: 310)
        .watches(media)
        .onAppear { media.refresh() }
    }

    @ViewBuilder private func cover(_ playback: Playback) -> some View {
        Group {
            if let artwork = media.artwork {
                Image(decorative: artwork, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else { icon(playback.player).frame(width: 72, height: 72) }
        }
        .onTapGesture { close(); open(playback.player) }
        .help("Open \(playback.player.name)")
    }

    private func icon(_ player: Player) -> some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleID)
        return Image(nsImage: url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage()).resizable().interpolation(.high)
    }

    @ViewBuilder private func progress(_ playback: Playback, _ length: TimeInterval) -> some View {
        // Moves only while the music does.
        if playback.isPlaying {
            TimelineView(.periodic(from: playback.asOf, by: 1)) { bar(playback.position(at: $0.date) ?? 0, length) }
        } else { bar(playback.position(at: Date()) ?? 0, length) }
    }

    private func bar(_ position: TimeInterval, _ length: TimeInterval) -> some View {
        VStack(spacing: 5) {
            ProgressView(value: min(position, length), total: length).progressViewStyle(.linear).controlSize(.small).tint(.primary)
            HStack {
                Text(Self.time(position))
                Spacer()
                Text("−" + Self.time(max(0, length.rounded() - position.rounded(.down))))
            }
            .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    static func time(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds)
        return whole >= 3600 ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60) : String(format: "%d:%02d", whole / 60, whole % 60)
    }

    private var controls: some View {
        HStack(spacing: 26) {
            button("backward.fill", "Previous", 17) { media.send(.previous) }
            button(media.playback?.isPlaying == true ? "pause.fill" : "play.fill", media.playback?.isPlaying == true ? "Pause" : "Play", 27) { media.send(.toggle) }
                .keyboardShortcut(.space, modifiers: [])
            button("forward.fill", "Next", 17) { media.send(.next) }
        }
        .frame(height: 34)
    }

    private func button(_ symbol: String, _ label: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).foregroundStyle(.primary).frame(width: 40, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.borderless).accessibilityLabel(label)
    }

    static func reason(_ player: Player) -> String { "To pause, skip and show covers here, BetterDock needs to control \(player.name). macOS asks you once." }
    static func refusal(_ player: Player) -> String { "BetterDock isn’t allowed to control \(player.name)." }

    private func notice(_ text: String, _ button: String, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button(button, action: action).systemGlassButton()
        }
    }

    private func open(_ player: Player) { NSWorkspace.shared.openApp(player.bundleID) }
}
