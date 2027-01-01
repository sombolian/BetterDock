import SwiftUI

/// All moments the live card knows: a switch for each, and a click shows it in the Dock.
struct MomentGallery: View {
    @ObservedObject var options: WidgetOptions

    private var kinds: [LiveMoment.Kind] { LiveMoment.Kind.allCases.filter { $0 != .power || PowerState.hasBattery } }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 2), spacing: 2) {
            ForEach(kinds) { kind in
                MomentRow(kind: kind, isOn: Binding(get: { !options.mutedMoments.contains(kind) }, set: { on in
                    if on { options.mutedMoments.remove(kind) } else { options.mutedMoments.insert(kind) }
                }))
            }
        }
        .padding(.horizontal, 12).padding(.top, 2).padding(.bottom, 8)
    }
}

private struct MomentRow: View {
    var kind: LiveMoment.Kind
    @Binding var isOn: Bool
    @State private var start: Date?
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            Button {
                start = Date()
                LiveCenter.shared.play(kind.sample)
            } label: {
                HStack(spacing: 9) {
                    let sample = kind.sample
                    Group {
                        if let start { MomentClock(start: start, motion: sample.motion) { MomentPicture(moment: sample, time: $0, side: 30) }.id(start) } else {
                            MomentPicture(moment: sample, time: MomentClock<EmptyView>.rest, side: 30)
                        }
                    }
                    .frame(width: 34, height: 36)
                    Text(kind.title).font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill").font(.system(size: 9)).foregroundStyle(.secondary).opacity(isHovered ? 1 : 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Show it in the Dock").accessibilityLabel("Show \(kind.title) in the Dock")
            .onHover { inside in
                isHovered = inside
                if inside { start = Date() }
            }
            Toggle(kind.title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
        .opacity(isOn ? 1 : 0.55)
        .frame(height: 40)
    }
}
