import SwiftUI

/// All that the one live widget keeps for when it is asked: the time, the weather, how
/// busy the Mac is, the four keys with their names, and the volume.
struct LiveHub: View {
    @ObservedObject private var ticker = MinuteTicker.shared
    @ObservedObject private var weather = WeatherCenter.shared
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var monitor = ActivityMonitor.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(ClockText.time(ticker.now)).font(.system(size: 34, weight: .medium)).monospacedDigit().fixedSize()
                    Text(ticker.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let moment = weather.report?.moment(at: ticker.now) {
                    VStack(spacing: 2) {
                        SkySymbol(code: moment.code, isDay: moment.isDay).font(.system(size: 20)).frame(height: 24)
                        Text(Temperature.text(moment.temperature, fahrenheit: options.usesFahrenheit)).font(.system(size: 15, weight: .semibold)).monospacedDigit().padding(.leading, 4)
                    }
                }
                let isMemory = options.activityFace == .memory
                LoadGauge(value: monitor.samples.last.map { isMemory ? $0.memory : $0.cpu }, isMemory: isMemory, size: 50)
            }
            .padding(.horizontal, 10).frame(height: 58)
            Spacer(minLength: 0)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach([0, 2], id: \.self) { row in
                    GridRow { ForEach(options.controls[row..<row + 2]) { HubKey(control: $0) } }
                }
            }
            Spacer(minLength: 0)
            HubVolume().padding(.horizontal, 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 15)
        .watches(monitor)
    }
}

/// A key as in Control Centre: its symbol in a circle, its name and whether it is on.
private struct HubKey: View {
    var control: CardControl
    @ObservedObject private var switches = SwitchStates.shared
    @ObservedObject private var volume = VolumeMonitor.shared
    @State private var isHovered = false

    var body: some View {
        let isOn = control.isOn(switches, volume)
        Button {
            // These show something else or end the session. The big shape would be in the way.
            if !control.isSwitch { LiveCenter.shared.dismissed.send() }
            if control == .mute { LiveCenter.shared.expectLoudness() }
            if !control.perform() { NSSound.beep() }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: control.symbol).font(.system(size: 15, weight: .semibold)).frame(width: 36, height: 36)
                    .background { Circle().fill(isOn ? AnyShapeStyle(control.tint.gradient) : AnyShapeStyle(.white.opacity(0.16))) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(control.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                    if control.isSwitch { Text(isOn ? "On" : "Off").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55)) }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 7).padding(.trailing, 8).frame(maxWidth: .infinity).frame(height: 50)
            .background { Capsule().fill(.white.opacity(isHovered ? 0.14 : 0.08)) }
            .contentShape(Capsule()).animation(.easeOut(duration: 0.15), value: isOn)
        }
        .buttonStyle(HubPress()).onHover { isHovered = $0 }
        .accessibilityLabel(control.title).accessibilityValue(control.isSwitch ? (isOn ? "On" : "Off") : "")
    }

    private struct HubPress: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
        }
    }
}

/// Click or drag to set it.
private struct HubVolume: View {
    @ObservedObject private var volume = VolumeMonitor.shared
    @State private var held: Double?
    @State private var isHovered = false

    var body: some View {
        let level = held ?? (volume.state.isMuted ? 0 : Double(volume.state.level ?? 0)), isThick = isHovered || held != nil
        HStack(spacing: 10) {
            Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 13, weight: .medium)).frame(width: 20).foregroundStyle(.white.opacity(0.8))
            GeometryReader { space in
                VolumeBar(level: level, height: isThick ? 10 : 7).frame(maxHeight: .infinity).contentShape(Rectangle())
                    .animation(.easeOut(duration: 0.12), value: isThick)
                    .gesture(DragGesture(minimumDistance: 0).onChanged {
                        let new = min(1, max(0, $0.location.x / space.size.width))
                        held = new
                        LiveCenter.shared.expectLoudness()
                        volume.set(Float(new))
                    }.onEnded { _ in held = nil })
                    .onHover { isHovered = $0 }
            }
        }
        .frame(height: 24)
        // Some displays have no volume of their own.
        .opacity(volume.state.level == nil ? 0.35 : 1).disabled(volume.state.level == nil)
        .accessibilityElement(children: .ignore).accessibilityLabel("Volume").accessibilityValue("\(Int((level * 100).rounded()))%")
        .accessibilityAdjustableAction { volume.set(Float(level) + ($0 == .increment ? 0.1 : -0.1)) }
    }
}
