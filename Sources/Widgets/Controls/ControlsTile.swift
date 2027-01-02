import SwiftUI

/// Four keys: switches of the Mac and things one does often.
struct ControlsTile: View {
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var switches = SwitchStates.shared
    @ObservedObject private var volume = VolumeMonitor.shared
    @Environment(\.cardLook) private var look

    var body: some View {
        CardPlate { size, side in
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(CardButton.all(.controls, look.form, in: size), options.controls)), id: \.1) { button, control in
                    CardKey(button: button, plate: .round, tint: isOn(control) ? control.tint : nil) {
                        Image(systemName: control.symbol).font(.system(size: button.frame.width * 0.4, weight: .semibold))
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .watches(switches).watches(volume)
    }

    private func isOn(_ control: CardControl) -> Bool {
        switch control {
        case .dark: switches.isDark
        case .mute: volume.state.isMuted
        case .awake: switches.isAwake
        default: false
        }
    }
}

/// The same four with their names.
struct ControlsPanel: View {
    @ObservedObject private var options = WidgetOptions.shared
    @Environment(\.closePanel) private var close

    var body: some View {
        VStack(spacing: 2) {
            ForEach(options.controls) { control in Row(control: control) { close(); _ = control.perform() } }
        }
        .padding(8)
        .frame(width: 210)
    }

    private struct Row: View {
        var control: CardControl
        var act: () -> Void
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            Button(action: act) {
                HStack(spacing: 10) {
                    Image(systemName: control.symbol).font(.system(size: 13, weight: .medium)).frame(width: 20)
                    Text(control.title).font(.system(size: 13))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).frame(height: 30).contentShape(shape)
                .background { shape.fill(Color.primary.opacity(isHovered ? 0.1 : 0)) }
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
        }
    }
}
