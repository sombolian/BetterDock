import SwiftUI

/// Keys in one row: switches of the Mac and things one does often.
struct ControlsTile: View {
    @ObservedObject private var options = WidgetOptions.shared
    @ObservedObject private var switches = SwitchStates.shared
    @ObservedObject private var volume = VolumeMonitor.shared
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        CardPlate { size, side in
            ZStack(alignment: .topLeading) {
                let hasPill = !look.hasTiles && !look.isFlat
                if hasPill {
                    let room = CGRect(origin: .zero, size: size).insetBy(dx: look.form == .tall ? side * 0.07 : 0, dy: look.form == .tall ? 0 : side * 0.07)
                    Capsule().fill(scheme == .dark || look.isClear ? Color.white.opacity(0.14) : .black.opacity(0.09))
                        .overlay { Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.32 : 0.5), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75) }
                        .frame(width: room.width, height: room.height).offset(x: room.minX, y: room.minY)
                }
                ForEach(Array(zip(CardButton.all(.controls, look.form, look.style, in: size), options.controls)), id: \.1) { button, control in
                    CardKey(button: button, plate: hasPill ? .segment : .none, tint: isOn(control) ? control.tint : nil) {
                        Image(systemName: control.symbol).font(.system(size: button.frame.width * 0.44, weight: .semibold))
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .watches(switches).watches(volume)
    }

    private func isOn(_ control: CardControl) -> Bool { control.isOn(switches, volume) }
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
