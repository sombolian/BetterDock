import SwiftUI

/// A moment in the small card: its picture, and two short lines beside it.
struct MomentFace: View {
    var shown: LiveCenter.Shown
    var side: CGFloat
    var form: CardForm
    /// The pointer is on it, and a click would do something.
    var isHeld = false

    private var moment: LiveMoment { shown.moment }

    var body: some View {
        MomentClock(start: shown.start, motion: moment.motion) { time in
            if form == .tall {
                VStack(spacing: side * 0.1) { picture(time); words(time, .center) }
            } else {
                HStack(spacing: side * (form == .narrow ? 0.05 : 0.17)) { picture(time); words(time, .leading) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore).accessibilityLabel([moment.title, moment.detail].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func picture(_ time: Double) -> some View { MomentPicture(moment: moment, time: time, side: side * 0.84) }

    private var room: CGFloat { side * (form == .tall ? 0.96 : form == .narrow ? 1.06 : 1.66) }

    private func words(_ time: Double, _ alignment: HorizontalAlignment) -> some View {
        let first = MomentMotion.out(MomentMotion.part(time, from: 0.06, for: 0.34)), second = MomentMotion.out(MomentMotion.part(time, from: 0.16, for: 0.34))
        return VStack(alignment: alignment, spacing: side * 0.03) {
            if case .volume(let level, let isMuted) = moment {
                VolumeBar(level: isMuted ? 0 : level, height: side * 0.15).frame(width: room * (form == .wide ? 0.9 : 0.86))
                small(isMuted ? "Muted" : "\(Int((level * 100).rounded()))%").monospacedDigit().padding(.top, side * 0.04)
            } else {
                Group {
                    if let percent = moment.percent {
                        Text("\(counted(percent, time))%").font(.system(size: side * (form == .tall ? 0.3 : 0.35), weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
                    } else {
                        FadingLine(text: form == .wide ? moment.title : Self.whole(short, size: side * 0.245, room: room * 1.28), size: side * 0.245, weight: .semibold, room: room, squeeze: form == .wide ? 1.16 : 1.28)
                    }
                }
                .opacity(first).offset(y: side * 0.12 * (1 - first))
                small(isHeld ? (form == .wide ? moment.action?.name : moment.action?.word) ?? line : line).opacity(second).offset(y: side * 0.12 * (1 - second))
            }
        }
        .frame(maxWidth: form == .tall ? room : nil)
    }

    /// Runs up to what there is.
    private func counted(_ percent: Int, _ time: Double) -> Int {
        guard case .charging = moment else { return percent }
        return Int((Double(percent) * MomentMotion.out(MomentMotion.part(time, from: 0.18, for: 0.95))).rounded())
    }

    /// As many whole words as there is room for. Half a letter of the next one says nothing.
    static func whole(_ text: String, size: CGFloat, room: CGFloat) -> String {
        var words = text.split(separator: " ")
        func width() -> CGFloat { (words.joined(separator: " ") as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width }
        while words.count > 1, width() > room { words.removeLast() }
        return words.isEmpty ? text : words.joined(separator: " ")
    }

    /// Where a word more would not fit.
    private var short: String { if case .welcome = moment { "Hello" } else { moment.title } }

    private var line: String {
        if form != .wide { return moment.word }
        return if case .low = moment { moment.title } else { moment.detail }
    }

    private func small(_ text: String) -> some View {
        FadingLine(text: text, size: side * 0.208, weight: .medium, room: room, squeeze: 1.28).foregroundStyle(.secondary)
    }
}

/// One line that fades out where there is no more room. Dots would take the place of two letters.
struct FadingLine: View {
    var text: String
    var size: CGFloat
    var weight: NSFont.Weight
    var room: CGFloat
    /// So much too long it may be to be set a little smaller instead.
    var squeeze: CGFloat = 1.16

    var body: some View {
        let title = Text(text).font(.system(size: size, weight: weight == .semibold ? .semibold : .medium)).lineLimit(1)
        let width = (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width
        if width <= room { title.fixedSize() } else if width <= room * squeeze { title.minimumScaleFactor(0.75).frame(width: room, alignment: .leading) } else {
            title.fixedSize().frame(width: room, alignment: .leading).clipped()
                .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
        }
    }
}

struct VolumeBar: View {
    var level: Double
    var height: CGFloat

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.18))
                Capsule().fill(.primary).frame(width: max(height, space.size.width * level)).opacity(level > 0 ? 1 : 0)
            }
            .animation(.snappy(duration: 0.18), value: level)
        }
        .frame(height: height)
    }
}
