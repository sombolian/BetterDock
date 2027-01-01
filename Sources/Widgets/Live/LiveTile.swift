import SwiftUI

/// The live card in the bar: a dark capsule that always has something to say.
/// Pointing at it lets it grow out of the bar. See `LiveStage`.
struct LiveTile: View {
    @ObservedObject private var center = LiveCenter.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        GeometryReader { space in
            let side = look.form == .tall ? space.size.width : space.size.height
            let second = look.form == .wide ? center.second : nil, gap = side * 0.1
            HStack(spacing: gap) {
                capsule { LiveFace(activity: center.main, side: side, form: second == nil ? look.form : .narrow) }
                if let second {
                    capsule { LiveBubble(activity: second, side: side) }.frame(width: side)
                        .transition(.scale(scale: 0.4, anchor: .leading).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.38, bounce: 0.24), value: center.activities)
            .animation(.spring(duration: 0.38, bounce: 0.24), value: center.main)
        }
        .environment(\.colorScheme, .dark).foregroundStyle(.white)
        .watches(center).watches(NowPlaying.shared).watches(TimerCenter.shared).watches(BatteryMonitor.shared).watches(VolumeMonitor.shared).watches(MinuteTicker.shared)
    }

    private func capsule(@ViewBuilder _ content: () -> some View) -> some View {
        content().frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { LivePlate() }.clipShape(Capsule(style: .continuous))
    }
}

/// Black like the glass of a screen that is off, with the finest of edges.
struct LivePlate: View {
    static let black = Color(white: 0.035)
    var body: some View {
        Capsule(style: .continuous).fill(Self.black).overlay { Capsule(style: .continuous).strokeBorder(.white.opacity(0.13), lineWidth: 1) }
    }
}

/// One activity in as few words as possible.
struct LiveFace: View {
    var activity: LiveActivity
    var side: CGFloat
    var form: CardForm
    @ObservedObject private var media = NowPlaying.shared
    @ObservedObject private var timer = TimerCenter.shared
    @ObservedObject private var ticker = MinuteTicker.shared

    var body: some View {
        Group {
            if form == .tall { VStack(spacing: side * 0.14) { leading; trailing } } else {
                HStack(spacing: side * (form == .narrow ? 0.1 : 0.13)) {
                    leading
                    if form == .wide { middle.frame(maxWidth: .infinity, alignment: .leading) } else if activity != .time { Spacer(minLength: 0) }
                    trailing
                }
                .padding(.leading, side * (activity == .time ? 0.25 : 0.17)).padding(.trailing, side * (form == .narrow ? 0.23 : 0.27))
            }
        }
        .id(activity)
        .transition(.blurReplace)
    }

    private var isOnHold: Bool { media.playback?.isPlaying != true }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .music:
            LiveCover(side: side * 0.64, radius: 0.5).overlay {
                if isOnHold { Circle().fill(.black.opacity(0.45)); Image(systemName: "pause.fill").font(.system(size: side * 0.22)) }
            }
        case .timer: TimerRing(countdown: timer.countdown, now: timer.now, width: side * 0.07).frame(width: side * 0.58, height: side * 0.58)
        default: Text(ClockText.digits(ticker.now).hour + ":" + ClockText.digits(ticker.now).minute)
            .font(.system(size: side * (form == .tall ? 0.28 : form == .narrow ? 0.33 : 0.36), weight: .semibold)).monospacedDigit().lineLimit(1).layoutPriority(1)
        }
    }

    @ViewBuilder private var middle: some View {
        switch activity {
        case .music: Text(media.playback?.track.title ?? "").font(.system(size: side * 0.19, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        case .timer: Text(timer.countdown.isPaused ? "Paused" : "Timer").font(.system(size: side * 0.2, weight: .semibold)).lineLimit(1)
        default: EmptyView()
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        // While nothing plays there is room for the time.
        case .music where isOnHold:
            let time = ClockText.digits(ticker.now)
            Text(time.hour + ":" + time.minute).font(.system(size: side * 0.28, weight: .semibold)).monospacedDigit().fixedSize()
        case .music: WaveBars(color: media.tint, isPlaying: media.playback?.isPlaying == true).frame(width: side * 0.36, height: side * 0.32)
        case .timer:
            let text = Countdown.brief(timer.countdown.left(at: timer.now))
            Text(timer.countdown.phase == .done ? "Done" : text.value + (text.unit == "min" ? "m" : "s"))
                .font(.system(size: side * 0.27, weight: .semibold)).monospacedDigit().foregroundStyle(Paint.orange).fixedSize()
        default:
            let day = ticker.now.formatted(.dateTime.day(.defaultDigits)), weekday = ticker.now.formatted(.dateTime.weekday(.abbreviated))
            Text(form == .tall ? weekday.uppercased() : "\(weekday) \(day)").font(.system(size: side * (form == .narrow ? 0.16 : 0.18), weight: .medium)).foregroundStyle(.white.opacity(0.6))
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

/// The second activity, as its picture alone.
private struct LiveBubble: View {
    var activity: LiveActivity
    var side: CGFloat
    @ObservedObject private var timer = TimerCenter.shared

    var body: some View {
        switch activity {
        case .music: LiveCover(side: side * 0.7, radius: 0.5)
        default:
            TimerRing(countdown: timer.countdown, now: timer.now, width: side * 0.07).frame(width: side * 0.68, height: side * 0.68)
                .overlay { Text(Countdown.brief(timer.countdown.left(at: timer.now)).value).font(.system(size: side * 0.24, weight: .semibold)).monospacedDigit() }
        }
    }
}

struct LiveCover: View {
    var side: CGFloat
    /// Of the side.
    var radius: CGFloat
    @ObservedObject private var media = NowPlaying.shared

    var body: some View {
        ZStack {
            if let artwork = media.artwork { Image(decorative: artwork, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } else {
                Color.white.opacity(0.14)
                Image(systemName: "music.note").font(.system(size: side * 0.44, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side * radius, style: .continuous))
    }
}
