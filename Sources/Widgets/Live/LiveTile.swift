import SwiftUI

/// The live card in the bar: always something to say, and no frame around it. It
/// stands in the glass like the icons do. Pointing at it lets it grow out of the
/// bar, and only then it gets a shape. See `LiveStage`.
struct LiveTile: View {
    @ObservedObject private var center = LiveCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    /// What a moment takes in the narrow form, and from where on there is room for the wide one.
    static let momentLength: CGFloat = 1.66, leastForWide: CGFloat = 2.5
    /// Moments are drawn a little smaller where there is less room.
    static func share(_ form: CardForm) -> CGFloat { form == .narrow ? 0.85 : form == .tall ? 0.94 : 1 }

    var body: some View {
        let isDark = look.isClear && !look.hasTiles || scheme == .dark
        GeometryReader { space in
            let side = look.form == .tall ? space.size.width : space.size.height
            let second = look.form == .wide ? center.second : nil, moment = options.growsForMoments ? nil : center.shown, length = space.size.width / side
            ZStack {
                if let moment {
                    let form = look.form == .wide && length < Self.leastForWide ? CardForm.narrow : look.form
                    MomentFace(shown: moment, side: side * Self.share(form), form: form, isHeld: center.isHeld)
                        // For these few seconds it may use the gaps beside the card. Nothing has to move for it.
                        .frame(width: form == .tall ? nil : max(space.size.width, side * Self.momentLength)).id(moment.id).transition(.blurReplace)
                } else {
                    LiveFace(activity: center.main, second: second, side: side, length: length).transition(.blurReplace)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
            .background { if look.hasTiles { TileBack(side: side) } }
            .animation(.spring(duration: 0.34, bounce: 0.15), value: moment?.id)
            .animation(.spring(duration: 0.36, bounce: 0.2), value: center.activities)
            .animation(.spring(duration: 0.36, bounce: 0.2), value: center.main)
        }
        .foregroundStyle(isDark ? Color.white : Color(white: 0.07))
        .environment(\.colorScheme, isDark ? .dark : .light)
        // On clear glass anything can be behind it.
        .shadow(color: .black.opacity(look.isClear && !look.hasTiles ? 0.55 : 0), radius: 2, y: 0.5)
        .watches(center).watches(NowPlaying.shared).watches(TimerCenter.shared).watches(BatteryMonitor.shared).watches(VolumeMonitor.shared).watches(MinuteTicker.shared)
        .watches(ClockTimers.shared).watches(MomentSources.shared).watches(NetworkMonitor.shared)
    }
}

/// The colour of the shapes that grow out of the bar: like the glass of a screen that is off.
enum LivePlate { static let black = Color(white: 0.035) }

/// One activity: its picture, and two short lines beside it.
private struct LiveFace: View {
    var activity: LiveActivity
    /// Stands at the end as a small picture.
    var second: LiveActivity?
    var side: CGFloat
    /// In shares of the side.
    var length: CGFloat
    @ObservedObject private var media = NowPlaying.shared
    @ObservedObject private var timer = TimerCenter.shared
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var clock = ClockTimers.shared
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    /// Of the two kinds of timers, the one this face is about.
    private var shown: (countdown: Countdown, now: Date) {
        if activity == .clockTimer, let entry = clock.entry ?? clock.last { return (entry.countdown, clock.now) }
        return (timer.countdown, timer.now)
    }

    private var isOnHold: Bool { media.playback?.isPlaying != true }
    private var isTile: Bool { look.hasTiles }

    var body: some View {
        Group {
            switch (look.form, activity) {
            case (.tall, .time): time
            case (.tall, _):
                VStack(spacing: side * 0.1) { picture; activity == .music ? AnyView(wave(0.24)) : AnyView(words) }.frame(maxHeight: .infinity, alignment: isTile && activity == .music ? .top : .center)
            case (.narrow, .time): time
            // A title would be cut after a few letters. One sees the cover anyway.
            case (.narrow, .music): HStack(spacing: isTile ? 0 : side * 0.2) { picture; wave(0.34).frame(maxWidth: isTile ? .infinity : nil) }
            case (.narrow, _): HStack(spacing: side * (isTile ? 0.12 : 0.13)) { picture; words }.padding(.horizontal, side * (isTile ? 0.14 : 0))
            case (.wide, .time): HStack(spacing: side * 0.16) { time; if let second { LiveBubble(activity: second, side: side * (isTile ? 0.96 : 1.08)) } }
            default:
                HStack(spacing: 0) {
                    picture.padding(.leading, isTile && activity != .music ? side * 0.12 : 0).padding(.trailing, side * LiveNeed.Share.gap)
                    words
                    Spacer(minLength: 0)
                    if let second { LiveBubble(activity: second, side: side * (isTile ? 0.96 : 1.08)).transition(.scale(scale: 0.5).combined(with: .opacity)).padding(.trailing, isTile ? side * 0.15 : 0) }
                    else if isTile, activity == .music, !isOnHold { wave(0.36).padding(.trailing, side * 0.24) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(activity)
        .transition(.blurReplace)
    }

    private var time: some View {
        let parts = ClockText.digits(ticker.now)
        return TimeWords(time: parts.hour + ":" + parts.minute, date: ticker.now, side: side).padding(.horizontal, side * (isTile ? 0.14 : 0))
    }

    /// As high as the icons.
    private var full: CGFloat { isTile ? 1 : LiveNeed.Share.cover }

    @ViewBuilder private var picture: some View {
        switch activity {
        case .music:
            let corners: CoverPicture.Corners = !isTile ? .all : look.form == .tall ? .top : .left
            CoverPicture(artwork: media.artwork, side: side * full, corners: corners)
                .overlay {
                    if isOnHold {
                        ZStack {
                            Color.black.opacity(0.3)
                            Image(systemName: "pause.fill").font(.system(size: side * 0.28)).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 2)
                        }
                        .clipShape(CoverShape(radius: side * full * CardSize.tileRadius, corners: corners))
                    }
                }
                // A little depth, as every icon next to it has.
                .shadow(color: .black.opacity(isTile ? 0 : 0.28), radius: side * 0.03, y: side * 0.02)
        default:
            let size = side * (isTile ? (look.form == .narrow ? 0.7 : 0.74) : look.form == .narrow ? 0.72 : CardText.picture)
            TimerRing(countdown: shown.countdown, now: shown.now, width: side * 0.08).frame(width: size, height: size)
                .overlay { Image(systemName: shown.countdown.phase == .done ? "bell.fill" : "timer").font(.system(size: size * 0.36, weight: .medium)).foregroundStyle(Paint.orange) }
        }
    }

    private func wave(_ height: CGFloat) -> some View {
        // On light glass the cover's colour would be too pale.
        WaveBars(color: scheme == .dark ? media.tint : Color(white: 0.07).opacity(0.75), isPlaying: !isOnHold).frame(width: side * height * 1.35, height: side * height)
    }

    @ViewBuilder private var words: some View {
        VStack(alignment: look.form == .tall ? .center : .leading, spacing: side * 0.02) {
            if activity == .music {
                // Until the wave or the second picture.
                let room = side * max(0.5, length - full - LiveNeed.Share.gap - (isTile ? (second == nil && isOnHold ? 0.16 : LiveNeed.Share.tail) : second == nil ? 0 : LiveNeed.Share.company))
                FadingLine(text: media.playback?.track.title ?? "", size: side * LiveNeed.Share.title(look.style), weight: .semibold, room: room)
                if isTile || isOnHold {
                    FadingLine(text: media.playback?.track.artist ?? "", size: side * LiveNeed.Share.artist(look.style), weight: .medium, room: room).foregroundStyle(.secondary)
                } else { wave(0.28).padding(.top, side * 0.04) }
            } else {
                let text = Countdown.brief(shown.countdown.left(at: shown.now)), isDone = shown.countdown.phase == .done
                Text(isDone ? "Done" : "\(text.value) \(text.unit)").font(.system(size: side * (look.form == .wide ? 0.36 : isTile ? 0.285 : 0.3), weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text(isDone ? "Timer" : shown.countdown.isPaused ? "Paused" : "left").font(.system(size: side * 0.215, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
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
