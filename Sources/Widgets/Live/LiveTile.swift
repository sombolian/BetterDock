import SwiftUI

/// The live card in the bar: always something to say, and no frame around it. It
/// stands in the glass like the icons do. Pointing at it lets it grow out of the
/// bar, and only then it gets a shape. See `LiveStage`.
struct LiveTile: View {
    @ObservedObject private var center = LiveCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isDark = look.isClear || scheme == .dark
        GeometryReader { space in
            let side = look.form == .tall ? space.size.width : space.size.height
            let second = look.form == .wide ? center.second : nil, moment = options.growsForMoments ? nil : center.shown
            ZStack {
                if let moment {
                    MomentFace(shown: moment, side: side, form: look.form, isHeld: center.isHeld).id(moment.id).transition(.blurReplace)
                } else {
                    HStack(spacing: side * 0.22) {
                        LiveFace(activity: center.main, side: side, form: look.form, hasCompany: second != nil)
                        if let second { LiveBubble(activity: second, side: side).transition(.scale(scale: 0.5).combined(with: .opacity)) }
                    }
                    .transition(.blurReplace)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
            .animation(.spring(duration: 0.34, bounce: 0.15), value: moment?.id)
            .animation(.spring(duration: 0.36, bounce: 0.2), value: center.activities)
            .animation(.spring(duration: 0.36, bounce: 0.2), value: center.main)
        }
        .foregroundStyle(isDark ? Color.white : Color(white: 0.07))
        .environment(\.colorScheme, isDark ? .dark : .light)
        // On clear glass anything can be behind it.
        .shadow(color: .black.opacity(look.isClear ? 0.55 : 0), radius: 2, y: 0.5)
        .watches(center).watches(NowPlaying.shared).watches(TimerCenter.shared).watches(BatteryMonitor.shared).watches(VolumeMonitor.shared).watches(MinuteTicker.shared)
        .watches(ClockTimers.shared).watches(MomentSources.shared).watches(NetworkMonitor.shared)
    }
}

/// The colour of the shapes that grow out of the bar: like the glass of a screen that is off.
enum LivePlate { static let black = Color(white: 0.035) }

/// One activity: its picture, and two short lines beside it.
private struct LiveFace: View {
    var activity: LiveActivity
    var side: CGFloat
    var form: CardForm
    /// Something else stands next to it, so there is less room for words.
    var hasCompany: Bool
    @ObservedObject private var media = NowPlaying.shared
    @ObservedObject private var timer = TimerCenter.shared
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var battery = BatteryMonitor.shared
    @ObservedObject private var clock = ClockTimers.shared
    @Environment(\.colorScheme) private var scheme

    private func charge(_ percent: Int) -> some View {
        BatteryRing(state: battery.state, width: side * 0.07).frame(width: side * 0.7, height: side * 0.7)
            .overlay { Text("\(percent)").font(.system(size: side * (percent == 100 ? 0.21 : 0.25), weight: .semibold)).monospacedDigit() }
            .accessibilityLabel("Battery \(percent)%")
    }

    /// Of the two kinds of timers, the one this face is about.
    private var shown: (countdown: Countdown, now: Date) {
        if activity == .clockTimer, let entry = clock.entry ?? clock.last { return (entry.countdown, clock.now) }
        return (timer.countdown, timer.now)
    }

    private var isOnHold: Bool { media.playback?.isPlaying != true }

    var body: some View {
        Group {
            if form == .tall {
                VStack(spacing: side * 0.12) { picture; lines(alignment: .center) }
            } else {
                HStack(spacing: side * (activity == .time ? 0.36 : 0.19)) {
                    picture
                    lines(alignment: activity == .time ? .center : .leading)
                    // The time alone would stand in a wide empty place.
                    if activity == .time, form == .wide, let percent = battery.state.percent { charge(percent) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(activity)
        .transition(.blurReplace)
    }

    @ViewBuilder private var picture: some View {
        switch activity {
        case .music:
            LiveCover(side: side * 0.78, radius: 0.17)
                .overlay {
                    if isOnHold {
                        RoundedRectangle(cornerRadius: side * 0.78 * 0.17, style: .continuous).fill(.black.opacity(0.28))
                        Image(systemName: "pause.fill").font(.system(size: side * 0.24)).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 2)
                    }
                }
                // A little depth, as every icon next to it has.
                .shadow(color: .black.opacity(0.28), radius: side * 0.03, y: side * 0.02)
        case .timer, .clockTimer: TimerRing(countdown: shown.countdown, now: shown.now, width: side * 0.08).frame(width: side * CardText.picture, height: side * CardText.picture)
                .overlay { Image(systemName: shown.countdown.phase == .done ? "bell.fill" : "timer").font(.system(size: side * 0.27, weight: .medium)).foregroundStyle(Paint.orange) }
        default: EmptyView()
        }
    }

    private func lines(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: side * 0.035) {
            switch activity {
            case .music where !isOnHold:
                name(media.playback?.track.title ?? "")
                WaveBars(color: wave, isPlaying: true).frame(width: side * 0.44, height: side * 0.26)
            case .timer, .clockTimer:
                let text = Countdown.brief(shown.countdown.left(at: shown.now)), isDone = shown.countdown.phase == .done
                big(isDone ? "Done" : "\(text.value) \(text.unit)")
                small(isDone ? "Timer" : shown.countdown.isPaused ? "Paused" : "left")
            default:
                big(ClockText.digits(ticker.now).hour + ":" + ClockText.digits(ticker.now).minute)
                small(ticker.now.formatted(.dateTime.weekday(.abbreviated)) + " " + ticker.now.formatted(.dateTime.day(.defaultDigits)))
            }
        }
    }

    /// On light glass the cover's colour would be too pale.
    private var wave: Color { scheme == .dark ? media.tint : Color(white: 0.07).opacity(0.75) }

    private func big(_ text: String) -> some View {
        Text(text).font(.system(size: side * (activity == .time && form != .tall ? 0.38 : form == .tall ? 0.3 : 0.33), weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    private func small(_ text: String) -> some View {
        Text(text).font(.system(size: side * 0.215, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
    }

    private func name(_ text: String) -> some View {
        FadingLine(text: text, size: side * 0.235, weight: .semibold, room: side * (form == .tall ? 0.96 : form == .narrow || hasCompany ? 1.02 : 1.72))
    }
}

/// The second activity, as its picture alone.
private struct LiveBubble: View {
    var activity: LiveActivity
    var side: CGFloat
    @ObservedObject private var timer = TimerCenter.shared
    @ObservedObject private var clock = ClockTimers.shared

    var body: some View {
        switch activity {
        case .music: LiveCover(side: side * 0.68, radius: 0.2)
        default:
            let isClock = activity == .clockTimer, countdown = isClock ? (clock.entry ?? clock.last)?.countdown ?? timer.countdown : timer.countdown, now = isClock ? clock.now : timer.now
            TimerRing(countdown: countdown, now: now, width: side * 0.07).frame(width: side * 0.68, height: side * 0.68)
                .overlay { Text(Countdown.brief(countdown.left(at: now)).value).font(.system(size: side * 0.24, weight: .semibold)).monospacedDigit() }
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
                Color(white: 0.5).opacity(0.3)
                Image(systemName: "music.note").font(.system(size: side * 0.44, weight: .semibold)).opacity(0.8)
            }
        }
        .frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side * radius, style: .continuous))
    }
}
