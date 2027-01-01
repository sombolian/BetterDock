import SwiftUI

/// What one shape of the live card shows once it has grown out of the bar.
enum LiveContent: Equatable {
    /// For a moment, by itself.
    case news(LiveActivity)
    /// For as long as the pointer is on it. Smaller in a stack with others.
    case open(LiveActivity, isAlone: Bool)

    var activity: LiveActivity { switch self { case .news(let activity), .open(let activity, _): activity } }

    /// One for everything that goes on, the one the small card shows next to the bar.
    static func stack(_ main: LiveActivity, _ activities: [LiveActivity]) -> [LiveContent] {
        let all = [main] + activities.filter { $0 != main }
        return all.map { .open($0, isAlone: all.count == 1) }
    }

    static let biggest = stack(.music, [.music, .timer, .time])

    var size: CGSize {
        switch self {
        case .news: CGSize(width: 312, height: 64)
        case .open(.music, _): CGSize(width: 364, height: 178)
        case .open(.timer, _): CGSize(width: 364, height: 98)
        case .open(_, let isAlone): CGSize(width: 364, height: isAlone ? 172 : 88)
        }
    }

    var radius: CGFloat { if case .news = self { 32 } else { 36 } }
}

struct LiveStageView: View {
    var content: LiveContent

    var body: some View {
        Group {
            switch content {
            case .news(let activity): LiveNews(activity: activity)
            case .open(.music, _): LiveMusic()
            case .open(.timer, _): LiveTimer()
            case .open(_, let isAlone): LiveDay(isAlone: isAlone)
            }
        }
        .frame(width: content.size.width, height: content.size.height)
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        .modifier(DrawnAsActive())
    }
}

/// The colour of the cover, as if it lit the card from the left.
private struct CoverGlow: View {
    @ObservedObject private var media = NowPlaying.shared
    var body: some View {
        LinearGradient(stops: [.init(color: media.tint.opacity(0.42), location: 0), .init(color: media.tint.opacity(0.1), location: 0.5), .init(color: .clear, location: 0.9)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private struct LiveNews: View {
    var activity: LiveActivity
    @ObservedObject private var media = NowPlaying.shared
    @ObservedObject private var battery = BatteryMonitor.shared
    @ObservedObject private var sound = VolumeMonitor.shared

    var body: some View {
        switch activity {
        case .power:
            let state = battery.state, color = state.isPluggedIn ? Paint.green : (state.percent ?? 100) <= 20 ? Paint.red : Color.white
            row(state.isPluggedIn ? "Charging" : (state.percent ?? 100) <= 20 ? "Low battery" : "On battery", state.brief) {
                Image(systemName: state.isPluggedIn ? "bolt.fill" : Self.battery(state.percent ?? 100)).font(.system(size: 19, weight: .semibold)).foregroundStyle(color)
            } end: {
                Text("\(state.percent ?? 0)%").font(.system(size: 20, weight: .semibold)).monospacedDigit().foregroundStyle(color)
            }
        case .sound:
            row(sound.state.device, "Connected") { Image(systemName: Self.symbol(sound.state.device)).font(.system(size: 20, weight: .medium)) } end: {
                if let level = sound.state.level { Text("\(Int((level * 100).rounded()))%").font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.6)) }
            }
        default:
            row(media.playback?.track.title ?? "", media.playback?.track.artist ?? "") { LiveCover(side: 44, radius: 0.26) } end: {
                WaveBars(color: media.tint, isPlaying: media.playback?.isPlaying == true).frame(width: 24, height: 20)
            }
            .background { CoverGlow().padding(-16) }
        }
    }

    private func row(_ title: String, _ detail: String, @ViewBuilder picture: () -> some View, @ViewBuilder end: () -> some View) -> some View {
        HStack(spacing: 11) {
            picture().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                if !detail.isEmpty { Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1) }
            }
            Spacer(minLength: 8)
            end()
        }
        .padding(.leading, 11).padding(.trailing, 22).frame(maxHeight: .infinity)
    }

    static func battery(_ percent: Int) -> String {
        "battery.\(percent <= 12 ? 0 : percent <= 37 ? 25 : percent <= 62 ? 50 : percent <= 87 ? 75 : 100)percent"
    }

    static func symbol(_ device: String) -> String {
        let name = device.lowercased()
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        return name.contains("phone") || name.contains("buds") || name.contains("beats") || name.contains("headset") ? "headphones" : "hifispeaker.fill"
    }
}

/// A round button on the black.
private struct LiveKey: View {
    var symbol: String
    var name: String
    var size: CGFloat
    var tint: Color?
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .medium)).foregroundStyle(tint ?? .white)
                .contentTransition(.symbolEffect(.replace.downUp.byLayer))
                .frame(width: 42, height: 42)
                .background { Circle().fill((tint ?? .white).opacity(tint != nil ? (isHovered ? 0.34 : 0.24) : isHovered ? 0.16 : 0)) }
                .contentShape(Circle())
        }
        .buttonStyle(LivePress()).onHover { isHovered = $0 }.accessibilityLabel(name)
    }

    private struct LivePress: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.scaleEffect(configuration.isPressed ? 0.88 : 1).animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
        }
    }
}

private struct LiveMusic: View {
    @ObservedObject private var media = NowPlaying.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                LiveCover(side: 62, radius: 0.2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.playback?.track.title ?? "Nothing playing").font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(media.playback?.track.artist ?? "").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer(minLength: 6)
                WaveBars(color: media.tint, isPlaying: media.playback?.isPlaying == true).frame(width: 26, height: 22)
            }
            Spacer(minLength: 0)
            if media.access == .granted {
                if let playback = media.playback, let length = playback.track.length, playback.position != nil { LiveScrubber(playback: playback, length: length) }
                HStack(spacing: 22) {
                    LiveKey(symbol: "backward.fill", name: "Previous", size: 18) { media.send(.previous) }
                    LiveKey(symbol: media.playback?.isPlaying == true ? "pause.fill" : "play.fill", name: media.playback?.isPlaying == true ? "Pause" : "Play", size: 27) { media.send(.toggle) }
                    LiveKey(symbol: "forward.fill", name: "Next", size: 18) { media.send(.next) }
                }
                .padding(.bottom, -6)
            } else if let player = media.target {
                Text(media.access == .denied ? MediaPanel.refusal(player) : MediaPanel.reason(player)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button(media.access == .denied ? "Open Settings…" : "Allow…") {
                    if media.access == .denied { NSWorkspace.shared.open(.privacy("Automation")) } else { media.allow() }
                }
                .buttonStyle(.plain).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 16).frame(height: 28).background { Capsule().fill(.white.opacity(0.16)) }.padding(.top, 8)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .background { CoverGlow().padding(-16) }
        .onAppear { media.refresh() }
    }
}

/// Where the song is. Click or drag to go elsewhere.
private struct LiveScrubber: View {
    var playback: Playback
    var length: TimeInterval
    /// Where the user holds it.
    @State private var held: TimeInterval?
    @State private var isHovered = false

    var body: some View {
        Group {
            if playback.isPlaying, held == nil {
                TimelineView(.periodic(from: playback.asOf, by: 1)) { row(playback.position(at: $0.date) ?? 0) }
            } else { row(held ?? playback.position(at: Date()) ?? 0) }
        }
        .frame(height: 20)
    }

    private func row(_ position: TimeInterval) -> some View {
        HStack(spacing: 10) {
            Text(MediaPanel.time(position)).frame(width: 36, alignment: .leading)
            GeometryReader { space in
                let share = min(1, max(0, position / length)), height: CGFloat = isHovered || held != nil ? 8 : 5
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule().fill(.white.opacity(0.9)).frame(width: max(height, space.size.width * share))
                }
                .frame(height: height).frame(maxHeight: .infinity).contentShape(Rectangle())
                .animation(.easeOut(duration: 0.12), value: height)
                .gesture(DragGesture(minimumDistance: 0).onChanged { held = length * min(1, max(0, $0.location.x / space.size.width)) }
                    .onEnded { _ in if let held { NowPlaying.shared.seek(to: held) }; held = nil })
                .onHover { isHovered = $0 }
            }
            Text("−" + MediaPanel.time(max(0, length - position))).frame(width: 40, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
    }
}

private struct LiveTimer: View {
    @ObservedObject private var center = TimerCenter.shared

    var body: some View {
        let countdown = center.countdown
        HStack(spacing: 15) {
            if let end = countdown.end {
                TimelineView(.periodic(from: end.addingTimeInterval(-countdown.length), by: 1)) { face(countdown, $0.date) }
            } else { face(countdown, Date()) }
            Spacer(minLength: 0)
            LiveKey(symbol: countdown.phase == .done ? "arrow.clockwise" : "xmark", name: "Reset", size: 15, tint: nil) { center.reset() }
                .background { Circle().fill(.white.opacity(0.12)) }.opacity(countdown.phase == .ready ? 0 : 1)
            if countdown.phase != .done {
                LiveKey(symbol: countdown.isRunning ? "pause.fill" : "play.fill", name: countdown.isRunning ? "Pause" : "Start", size: 17, tint: Paint.orange) { center.toggle() }
            }
        }
        .padding(.horizontal, 20)
    }

    private func face(_ countdown: Countdown, _ now: Date) -> some View {
        HStack(spacing: 15) {
            TimerRing(countdown: countdown, now: now, width: 5.5).frame(width: 58, height: 58)
                .overlay { Image(systemName: countdown.phase == .done ? "bell.fill" : "timer").font(.system(size: 20, weight: .medium)).foregroundStyle(Paint.orange) }
            VStack(alignment: .leading, spacing: 0) {
                Text(countdown.phase == .done ? "Done" : Countdown.text(countdown.left(at: now))).font(.system(size: 30, weight: .medium)).monospacedDigit().fixedSize()
                Text("\(Int(countdown.length / 60)) min timer").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)).fixedSize()
            }
        }
    }
}

/// The time, the weather and the week.
private struct LiveDay: View {
    /// The week only when there is room for it.
    var isAlone: Bool
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var weather = WeatherCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var battery = BatteryMonitor.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: isAlone ? .top : .center) {
                VStack(alignment: .leading, spacing: isAlone ? 1 : 0) {
                    Text(ClockText.time(ticker.now)).font(.system(size: isAlone ? 38 : 30, weight: .medium)).monospacedDigit().fixedSize()
                    Text(ticker.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                if let moment = weather.report?.moment(at: ticker.now) {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 6) {
                            SkySymbol(code: moment.code, isDay: moment.isDay).font(.system(size: 20))
                            Text(Temperature.text(moment.temperature, fahrenheit: options.usesFahrenheit)).font(.system(size: 24, weight: .medium)).monospacedDigit()
                        }
                        Text(options.place?.name ?? "").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                } else if let percent = battery.state.percent {
                    HStack(spacing: 7) {
                        BatteryRing(state: battery.state, width: 4).frame(width: 26, height: 26)
                        Text("\(percent)%").font(.system(size: 17, weight: .medium)).monospacedDigit()
                    }
                    .padding(.top, isAlone ? 4 : 0)
                }
            }
            if isAlone { Spacer(minLength: 0); week }
        }
        .padding(.horizontal, 24).padding(.vertical, isAlone ? 16 : 12)
    }

    private var week: some View {
            HStack(spacing: 0) {
                ForEach(WeekStrip.days(of: ticker.now), id: \.date) { item in
                    VStack(spacing: 3) {
                        Text(item.letter).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                        Text(item.number).font(.system(size: 14, weight: item.isToday ? .bold : .medium)).monospacedDigit().frame(width: 26, height: 26)
                            .background { if item.isToday { Circle().fill(Paint.red) } }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, -4)
    }
}
