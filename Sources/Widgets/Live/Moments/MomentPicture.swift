import AppKit
import SwiftUI

/// The moving picture of a moment, in a square.
struct MomentPicture: View {
    var moment: LiveMoment
    /// Seconds since it began.
    var time: Double
    var side: CGFloat

    var body: some View {
        Group {
            switch moment {
            case .charging(let state): FlaskPicture(story: .filling, percent: state.percent ?? 100, time: time, side: side)
            case .unplugged(let state): FlaskPicture(story: .unplugged, percent: state.percent ?? 100, time: time, side: side)
            case .charged: FlaskPicture(story: .full, percent: 100, time: time, side: side)
            case .low(let percent): FlaskPicture(story: .low, percent: percent, time: time, side: side)
            case .saving(let isOn, let percent): FlaskPicture(story: isOn ? .saving : .normal, percent: percent, time: time, side: side)
            case .volume(let level, let isMuted): SpeakerPicture(level: level, isMuted: isMuted, side: side)
            case .output(let name): DevicePicture(symbol: LiveNews.symbol(name), time: time, side: side)
            case .download: DownloadPicture(time: time, side: side)
            case .disk(_, let isThere): DiskPicture(isThere: isThere, time: time, side: side)
            case .language(let language, let before): KeyPicture(old: before?.letter, new: language.letter, time: time, side: side)
            case .online(let isOnline): NetworkPicture(isOnline: isOnline, time: time, side: side)
            case .microphone(let isOn, _): MicrophonePicture(isOn: isOn, time: time, side: side)
            case .timer: BellPicture(time: time, side: side)
            case .welcome(let hour): SkyPicture(hour: hour, time: time, side: side)
            case .song: SongPicture(time: time, side: side)
            }
        }
        .frame(width: side, height: side)
    }
}

private typealias Motion = MomentMotion

private extension GraphicsContext {
    /// Lines that fly off in all directions.
    func sparks(_ count: Int, around centre: CGPoint, from: CGFloat, to: CGFloat, share: Double, width: CGFloat, color: Color) {
        guard share > 0, share < 1 else { return }
        for index in 0..<count {
            // Not all equally far, or it looks like a cog.
            let angle = (Double(index) + 0.5) / Double(count) * 2 * .pi, reach = index.isMultiple(of: 2) ? 1 : 0.72
            let head = from + (to - from) * reach * MomentMotion.out(share), tail = from + (to - from) * reach * MomentMotion.out(max(0, share - 0.28))
            var line = Path()
            line.move(to: CGPoint(x: centre.x + cos(angle) * tail, y: centre.y + sin(angle) * tail))
            line.addLine(to: CGPoint(x: centre.x + cos(angle) * head, y: centre.y + sin(angle) * head))
            stroke(line, with: .color(color.opacity(1 - share * share)), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }

    /// A ring that grows and fades.
    func ripple(around centre: CGPoint, from: CGFloat, to: CGFloat, share: Double, width: CGFloat, color: Color) {
        guard share > 0, share < 1 else { return }
        let radius = from + (to - from) * MomentMotion.out(share)
        stroke(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)), with: .color(color.opacity(1 - share)), lineWidth: width * (1 - share * 0.6))
    }
}

// MARK: Battery

/// The battery as a round flask. What is in it rises, falls and sloshes.
private struct FlaskPicture: View {
    enum Story { case filling, unplugged, full, low, saving, normal }
    var story: Story
    var percent: Int
    var time: Double
    var side: CGFloat
    @Environment(\.colorScheme) private var scheme

    private var level: Double {
        let share = Double(percent) / 100
        switch story {
        case .filling, .full: return share * Motion.spring(time, from: 0.16, pace: 0.75, bounce: 0.34)
        // It spills a little when the cable is pulled.
        case .low: return share + 0.22 * (1 - Motion.out(Motion.part(time, from: 0.1, for: 0.9)))
        default: return share
        }
    }

    /// How high the waves are, in shares of the flask.
    private var waves: Double {
        let (start, height): (Double, Double) = switch story { case .filling, .full: (0.2, 0.085); case .unplugged: (0.04, 0.1); case .low: (0.1, 0.06); default: (0.1, 0.05) }
        guard time > start else { return 0 }
        return height * exp(-1.25 * (time - start)) * (1 - Motion.inOut(Motion.part(time, from: 2.3, for: 0.7)))
    }

    private var liquid: Color {
        let neutral = scheme == .dark ? Color(white: 0.92) : Color(white: 0.3)
        return switch story {
        case .filling, .full: Paint.green
        case .low: Paint.red
        case .unplugged: Paint.green.mixed(with: percent <= 20 ? Paint.red : neutral, Motion.inOut(Motion.part(time, from: 0.12, for: 0.7)))
        case .saving: neutral.mixed(with: Paint.yellow, Motion.inOut(Motion.part(time, from: 0.15, for: 0.7)))
        case .normal: Paint.yellow.mixed(with: neutral, Motion.inOut(Motion.part(time, from: 0.15, for: 0.7)))
        }
    }

    private var symbol: String? {
        switch story { case .filling, .unplugged: "bolt.fill"; case .low: "exclamationmark"; case .saving, .normal: "leaf.fill"; case .full: nil }
    }

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2), radius = side * 0.41, rim = side * 0.045
            let flask = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            let inner = radius - rim * 1.5, glass = Path(ellipseIn: CGRect(x: centre.x - inner, y: centre.y - inner, width: inner * 2, height: inner * 2))
            context.fill(flask, with: .color(.primary.opacity(0.1)))

            let front = surface(centre, inner, phase: time * 7.5), back = surface(centre, inner, phase: time * 5.5 + 2.4)
            context.drawLayer { layer in
                layer.clip(to: glass)
                layer.fill(back, with: .color(liquid.opacity(0.45)))
                layer.fill(front, with: .linearGradient(Gradient(colors: [liquid.mixed(with: .white, 0.22), liquid]), startPoint: CGPoint(x: centre.x, y: centre.y - inner), endPoint: CGPoint(x: centre.x, y: centre.y + inner)))
            }
            draw(symbolIn: context, centre, front)
            if story == .full { check(in: context, centre) }

            context.stroke(flask.strokedInside(rim), with: .color(.primary.opacity(0.2)), lineWidth: rim)
            glow(in: context, centre, radius - rim / 2, rim)
        }
        .frame(width: side * 1.5, height: side * 1.25)
        .rotationEffect(.degrees(story == .low ? sin(time * 34) * 7 * exp(-5 * max(0, time - 0.15)) * (time > 0.15 ? 1 : 0) : 0))
    }

    private func surface(_ centre: CGPoint, _ radius: CGFloat, phase: Double) -> Path {
        let height = centre.y + radius - radius * 2 * level, swing = radius * 2 * waves
        var path = Path()
        path.move(to: CGPoint(x: centre.x - radius, y: centre.y + radius))
        for step in 0...24 {
            let share = Double(step) / 24
            path.addLine(to: CGPoint(x: centre.x - radius + radius * 2 * share, y: height + sin(share * 5.2 + phase) * swing))
        }
        path.addLine(to: CGPoint(x: centre.x + radius, y: centre.y + radius))
        path.closeSubpath()
        return path
    }

    /// White where the liquid is behind it, and like the words above it.
    private func draw(symbolIn context: GraphicsContext, _ centre: CGPoint, _ liquid: Path) {
        guard let symbol else { return }
        var scale = Motion.spring(time, from: 0.24, pace: 2.6, bounce: 0.55), drop = 0.0, turn = -16 * (1 - min(1, scale)), opacity = 1.0
        if story == .unplugged {
            // It loses its hold and falls out.
            let fall = Motion.part(time, from: 0.1, for: 0.5)
            (scale, drop, turn, opacity) = (1, fall * fall * side * 0.5, 42 * fall, 1 - Motion.part(time, from: 0.34, for: 0.24))
        } else if story == .normal { opacity = 1 - Motion.part(time, from: 1.1, for: 0.4) }
        guard scale > 0.01, opacity > 0 else { return }
        func draw(_ color: Color, in context: GraphicsContext) {
            var context = context
            context.opacity = opacity
            context.translateBy(x: centre.x, y: centre.y + drop)
            context.rotate(by: .degrees(turn))
            context.scaleBy(x: scale, y: scale)
            context.draw(context.resolve(Text(Image(systemName: symbol)).font(.system(size: side * 0.37, weight: .semibold)).foregroundStyle(color)), at: .zero)
        }
        draw(.primary.opacity(0.75), in: context)
        var wet = context
        wet.clip(to: liquid)
        draw(story == .saving || story == .normal ? .black.opacity(0.7) : .white, in: wet)
    }

    private func check(in context: GraphicsContext, _ centre: CGPoint) {
        var line = Path()
        line.move(to: CGPoint(x: centre.x - side * 0.16, y: centre.y + side * 0.015))
        line.addLine(to: CGPoint(x: centre.x - side * 0.045, y: centre.y + side * 0.13))
        line.addLine(to: CGPoint(x: centre.x + side * 0.17, y: centre.y - side * 0.12))
        context.stroke(line.trimmedPath(from: 0, to: Motion.out(Motion.part(time, from: 0.62, for: 0.34))), with: .color(.white), style: StrokeStyle(lineWidth: side * 0.085, lineCap: .round, lineJoin: .round))
    }

    /// A light runs once around the rim. Where it meets its beginning, it sparks.
    private func glow(in context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat, _ rim: CGFloat) {
        let sparkle = story == .full ? 0.95 : 0.66
        switch story {
        case .filling, .full:
            let run = Motion.inOut(Motion.part(time, from: 0.04, for: 0.62)), fade = 1 - Motion.inOut(Motion.part(time, from: 1.5, for: 0.9))
            if run > 0 {
                var ring = Path()
                ring.addArc(center: centre, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * run), clockwise: false)
                // What stays of it is a thin green line.
                context.stroke(ring, with: .color(Paint.green.opacity(0.45 + 0.55 * fade)), style: StrokeStyle(lineWidth: rim * (1 + 0.5 * fade), lineCap: .round))
            }
            context.sparks(story == .full ? 14 : 10, around: centre, from: radius + rim, to: radius + side * 0.2, share: Motion.part(time, from: sparkle, for: 0.55), width: rim * 0.8, color: Paint.green)
        case .low:
            for start in [0.3, 1.1] { context.ripple(around: centre, from: radius, to: radius + side * 0.17, share: Motion.part(time, from: start, for: 0.8), width: rim * 1.4, color: Paint.red) }
        default: break
        }
    }
}

private extension Path {
    /// The same circle, so that a stroke along it stays inside.
    func strokedInside(_ width: CGFloat) -> Path { Path(ellipseIn: boundingRect.insetBy(dx: width / 2, dy: width / 2)) }
}

extension Color {
    /// Some of another one in it.
    func mixed(with other: Color, _ share: Double) -> Color {
        guard share > 0 else { return self }
        guard share < 1, let from = NSColor(self).usingColorSpace(.sRGB), let to = NSColor(other).usingColorSpace(.sRGB) else { return other }
        func mix(_ a: CGFloat, _ b: CGFloat) -> Double { Double(a) + (Double(b) - Double(a)) * share }
        return Color(.sRGB, red: mix(from.redComponent, to.redComponent), green: mix(from.greenComponent, to.greenComponent), blue: mix(from.blueComponent, to.blueComponent), opacity: mix(from.alphaComponent, to.alphaComponent))
    }
}

// MARK: Sound

private struct SpeakerPicture: View {
    var level: Double
    var isMuted: Bool
    var side: CGFloat

    var body: some View {
        Image(systemName: isMuted ? "speaker.slash.fill" : level <= 0 ? "speaker.fill" : "speaker.wave.3.fill", variableValue: isMuted ? 1 : level)
            .font(.system(size: side * 0.46, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .animation(.snappy(duration: 0.2), value: isMuted)
            .foregroundStyle(isMuted ? Paint.red : Color.primary)
    }
}

/// Headphones or a speaker. They turn towards you, and two rings of sound go out.
private struct DevicePicture: View {
    var symbol: String
    var time: Double
    var side: CGFloat

    var body: some View {
        let come = Motion.spring(time, from: 0.05, pace: 1.5, bounce: 0.42)
        ZStack {
            Canvas { context, size in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                for start in [0.34, 0.62, 0.9] { context.ripple(around: centre, from: side * 0.26, to: side * 0.62, share: Motion.part(time, from: start, for: 0.95), width: side * 0.045, color: Paint.blue) }
            }
            .frame(width: side * 1.5, height: side * 1.25)
            Image(systemName: symbol).font(.system(size: side * 0.52, weight: .medium))
                .scaleEffect(0.5 + 0.5 * come).opacity(Motion.part(time, from: 0.03, for: 0.15))
                .rotation3DEffect(.degrees(110 * (1 - come)), axis: (0, 1, 0), perspective: 0.5)
        }
    }
}

// MARK: Files and disks

/// An arrow falls into a round tray, and a check mark comes of it.
private struct DownloadPicture: View {
    var time: Double
    var side: CGFloat

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2), isDone = Motion.part(time, from: 0.86, for: 0.16)
            let hit = Motion.spring(time, from: 0.44, pace: 2.4, bounce: 0.6), pop = Motion.spring(time, from: 0, pace: 2.2, bounce: 0.35)
            // It gives a little when the arrow lands.
            let radius = side * 0.4 * pop, sink = time > 0.44 ? side * 0.05 * (1 - hit) : 0
            let disc = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius + sink, width: radius * 2, height: radius * 2))
            context.ripple(around: centre, from: side * 0.38, to: side * 0.6, share: Motion.part(time, from: 0.9, for: 0.6), width: side * 0.05, color: Paint.blue)
            context.fill(disc, with: .linearGradient(Gradient(colors: [Paint.blue.mixed(with: .white, 0.2), Paint.blue]), startPoint: CGPoint(x: centre.x, y: centre.y - radius), endPoint: CGPoint(x: centre.x, y: centre.y + radius)))
            var inside = context
            inside.clip(to: disc)
            if isDone < 1 {
                let fall = Motion.part(time, from: 0.14, for: 0.3), y = centre.y + sink - side * 0.75 * (1 - fall * fall)
                inside.opacity = 1 - isDone
                inside.draw(inside.resolve(Text(Image(systemName: "arrow.down")).font(.system(size: side * 0.4, weight: .bold)).foregroundStyle(.white)), at: CGPoint(x: centre.x, y: y))
                inside.opacity = 1
            }
            var line = Path()
            line.move(to: CGPoint(x: centre.x - side * 0.16, y: centre.y + side * 0.015))
            line.addLine(to: CGPoint(x: centre.x - side * 0.045, y: centre.y + side * 0.13))
            line.addLine(to: CGPoint(x: centre.x + side * 0.17, y: centre.y - side * 0.12))
            inside.stroke(line.trimmedPath(from: 0, to: Motion.out(Motion.part(time, from: 0.94, for: 0.3))), with: .color(.white), style: StrokeStyle(lineWidth: side * 0.085, lineCap: .round, lineJoin: .round))
        }
        .frame(width: side * 1.5, height: side * 1.25)
    }
}

/// It slides in and its light blinks, or it lifts off.
private struct DiskPicture: View {
    var isThere: Bool
    var time: Double
    var side: CGFloat

    var body: some View {
        let come = Motion.spring(time, from: 0.04, pace: 1.7, bounce: 0.4), leave = Motion.inOut(Motion.part(time, from: 0.3, for: 0.5))
        let blinks = isThere && time > 0.5 && time < 1.7 && Int(time * 7).isMultiple(of: 2)
        ZStack {
            Image(systemName: isThere ? "externaldrive.fill" : "externaldrive").font(.system(size: side * 0.5, weight: .medium))
                .offset(y: isThere ? side * 0.5 * (1 - come) : -side * 0.07 * leave).opacity(isThere ? Motion.part(time, from: 0.04, for: 0.2) : 1 - 0.45 * leave)
            if isThere {
                Image(systemName: "checkmark.circle.fill").font(.system(size: side * 0.3, weight: .bold)).symbolRenderingMode(.palette).foregroundStyle(.white, Paint.green)
                    .scaleEffect(Motion.spring(time, from: 1.15, pace: 2.4, bounce: 0.5)).offset(x: side * 0.29, y: side * 0.2)
                Circle().fill(Paint.green).frame(width: side * 0.09).offset(x: side * 0.19, y: side * 0.11).opacity(blinks ? 1 : 0)
            } else {
                Image(systemName: "eject.fill").font(.system(size: side * 0.24, weight: .bold)).offset(y: side * 0.36 - side * 0.05 * leave).opacity(leave)
            }
        }
    }
}

// MARK: Keyboard

/// A key that turns over, from one language to the next.
private struct KeyPicture: View {
    var old: String?
    var new: String
    var time: Double
    var side: CGFloat

    var body: some View {
        let turn = Motion.spring(time, from: 0.02, pace: 1.7, bounce: 0.3), isOld = turn < 0.5 && old != nil
        let shape = RoundedRectangle(cornerRadius: side * 0.2, style: .continuous)
        ZStack {
            shape.fill(.primary.opacity(0.14))
            shape.strokeBorder(.primary.opacity(0.24), lineWidth: max(1, side * 0.03))
            Text(isOld ? old ?? "" : new).font(.system(size: side * 0.42, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.5)
                .rotation3DEffect(.degrees(isOld ? 0 : 180), axis: (1, 0, 0))
        }
        .frame(width: side * 0.78, height: side * 0.78)
        .rotation3DEffect(.degrees(old == nil ? 180 : 180 * turn), axis: (1, 0, 0), perspective: 0.45)
    }
}

// MARK: Network and microphone

private struct NetworkPicture: View {
    var isOnline: Bool
    var time: Double
    var side: CGFloat

    var body: some View {
        // Bar by bar, twice, and then it holds.
        let isThere = time > 1, sweep = isThere ? 1 : (time / 0.5).truncatingRemainder(dividingBy: 1) * 1.15
        let shake = time > 0.25 ? sin(time * 32) * exp(-5 * (time - 0.25)) * 0.07 : 0
        ZStack {
            Canvas { context, size in
                if isOnline { context.ripple(around: CGPoint(x: size.width / 2, y: size.height / 2), from: side * 0.3, to: side * 0.62, share: Motion.part(time, from: 1.02, for: 0.7), width: side * 0.05, color: Paint.green) }
            }
            .frame(width: side * 1.5, height: side * 1.25)
            Image(systemName: isOnline ? "wifi" : "wifi.slash", variableValue: isOnline ? sweep : 1).font(.system(size: side * 0.5, weight: .semibold))
                .foregroundStyle(isOnline && isThere ? Paint.green : isOnline ? Color.primary : Paint.orange)
                .offset(x: isOnline ? 0 : side * shake)
        }
    }
}

private struct MicrophonePicture: View {
    var isOn: Bool
    var time: Double
    var side: CGFloat

    var body: some View {
        let pop = Motion.spring(time, from: 0.02, pace: 2.1, bounce: 0.42)
        ZStack {
            Canvas { context, size in
                guard isOn else { return }
                for start in [0.25, 0.75, 1.15] { context.ripple(around: CGPoint(x: size.width / 2, y: size.height / 2), from: side * 0.36, to: side * 0.6, share: Motion.part(time, from: start, for: 0.8), width: side * 0.05, color: Paint.orange) }
            }
            .frame(width: side * 1.5, height: side * 1.25)
            Circle().fill(isOn ? AnyShapeStyle(Paint.orange.gradient) : AnyShapeStyle(.primary.opacity(0.16))).frame(width: side * 0.76).scaleEffect(pop)
            Image(systemName: isOn ? "mic.fill" : "mic.slash.fill").font(.system(size: side * 0.37, weight: .semibold)).foregroundStyle(isOn ? Color.white : .primary)
                .scaleEffect(Motion.spring(time, from: 0.1, pace: 2.4, bounce: 0.5))
        }
    }
}

// MARK: Timer, greeting, song

private struct BellPicture: View {
    var time: Double
    var side: CGFloat

    var body: some View {
        ZStack {
            Canvas { context, size in
                for start in [0.1, 0.6, 1.1] { context.ripple(around: CGPoint(x: size.width / 2, y: size.height / 2), from: side * 0.3, to: side * 0.6, share: Motion.part(time, from: start, for: 0.85), width: side * 0.05, color: Paint.orange) }
            }
            .frame(width: side * 1.5, height: side * 1.25)
            Image(systemName: "bell.fill").font(.system(size: side * 0.5, weight: .semibold)).foregroundStyle(Paint.orange)
                .rotationEffect(.degrees(26 * sin(time * 17) * exp(-1.9 * time)), anchor: .init(x: 0.5, y: 0.08))
        }
    }
}

/// The sky outside, as round as a porthole. The sun or the moon comes up in it.
private struct SkyPicture: View {
    var hour: Int
    var time: Double
    var side: CGFloat

    private var colors: [Color] {
        switch hour {
        case 5..<12: [Color(rgb: 0x5AA9F0), Color(rgb: 0xFFC27A)]
        case 12..<18: [Color(rgb: 0x2F8CEB), Color(rgb: 0x9AD3FA)]
        case 18..<21: [Color(rgb: 0x5B4B9A), Color(rgb: 0xFF9A66)]
        default: [Color(rgb: 0x101A3D), Color(rgb: 0x3A4C8C)]
        }
    }
    private var isNight: Bool { hour >= 21 || hour < 5 }

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2), radius = side * 0.41 * (0.7 + 0.3 * Motion.spring(time, from: 0, pace: 2, bounce: 0.3))
            let sky = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            let rise = Motion.spring(time, from: 0.15, pace: 0.8, bounce: 0.3), place = CGPoint(x: centre.x, y: centre.y + radius * (1.5 - 1.55 * rise))
            context.clip(to: sky)
            context.fill(sky, with: .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: centre.x, y: centre.y - radius), endPoint: CGPoint(x: centre.x, y: centre.y + radius)))
            if isNight {
                for (index, star) in [(-0.55, -0.35), (0.5, -0.55), (0.62, 0.2), (-0.35, 0.5), (0.1, -0.78), (-0.72, 0.15)].enumerated() {
                    let shine = 0.45 + 0.4 * sin(min(time, 2.4) * 5 + Double(index) * 1.9), dot = side * (index.isMultiple(of: 2) ? 0.035 : 0.025)
                    context.fill(Path(ellipseIn: CGRect(x: centre.x + radius * star.0 - dot / 2, y: centre.y + radius * star.1 - dot / 2, width: dot, height: dot)), with: .color(.white.opacity(shine * Motion.part(time, from: 0.1 * Double(index), for: 0.3))))
                }
                context.draw(context.resolve(Text(Image(systemName: "moon.fill")).font(.system(size: side * 0.36)).foregroundStyle(Color(rgb: 0xFFF1C9))), at: place)
            } else {
                let sun = radius * 0.42
                context.fill(Path(ellipseIn: CGRect(x: place.x - radius * 1.1, y: place.y - radius * 1.1, width: radius * 2.2, height: radius * 2.2)),
                             with: .radialGradient(Gradient(colors: [.white.opacity(0.55), .white.opacity(0)]), center: place, startRadius: sun * 0.6, endRadius: radius * 1.1))
                context.sparksStill(around: place, from: sun * 1.3, to: sun * 1.3 + radius * 0.17 * Motion.out(Motion.part(time, from: 0.55, for: 0.5)), turn: min(time, 2.4) * 0.5, width: side * 0.032)
                context.fill(Path(ellipseIn: CGRect(x: place.x - sun, y: place.y - sun, width: sun * 2, height: sun * 2)), with: .color(Color(rgb: 0xFFE27A)))
            }
        }
        .frame(width: side, height: side)
    }
}

private extension GraphicsContext {
    /// The rays of the sun.
    func sparksStill(around centre: CGPoint, from: CGFloat, to: CGFloat, turn: Double, width: CGFloat) {
        guard to - from > 0.3 else { return }
        for index in 0..<10 {
            let angle = Double(index) / 10 * 2 * .pi + turn
            var line = Path()
            line.move(to: CGPoint(x: centre.x + cos(angle) * from, y: centre.y + sin(angle) * from))
            line.addLine(to: CGPoint(x: centre.x + cos(angle) * to, y: centre.y + sin(angle) * to))
            stroke(line, with: .color(Color(rgb: 0xFFE27A)), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }
}

/// The cover turns around like a record that was put on.
private struct SongPicture: View {
    var time: Double
    var side: CGFloat

    var body: some View {
        let turn = Motion.spring(time, from: 0.04, pace: 1.1, bounce: 0.28)
        LiveCover(side: side * 0.94, radius: 0.17)
            .shadow(color: .black.opacity(0.28), radius: side * 0.03, y: side * 0.02)
            .scaleEffect(0.72 + 0.28 * turn).opacity(Motion.part(time, from: 0.02, for: 0.16))
            .rotation3DEffect(.degrees(-150 * (1 - turn)), axis: (0.12, 1, 0), perspective: 0.5)
    }
}
