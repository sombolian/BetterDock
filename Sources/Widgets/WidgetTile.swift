import SwiftUI

/// A widget in the bar, drawn on Apple's icon grid in whatever square it gets.
struct WidgetTile: View {
    var widget: DockWidget

    var body: some View {
        switch widget {
        case .clock: ClockTile()
        case .calendar: CalendarTile()
        case .weather: WeatherTile()
        case .battery: BatteryTile()
        case .media: MediaTile()
        case .notes: NotesTile()
        case .timer: TimerTile()
        case .activity: ActivityTile()
        case .shortcuts: ShortcutsTile()
        }
    }
}

/// What a click on a widget opens.
struct WidgetPanel: View {
    var widget: DockWidget
    var edge = DockEdge.bottom
    var close: () -> Void

    var body: some View {
        Group {
            switch widget {
            case .clock: ClockPanel()
            case .calendar: CalendarPanel()
            case .weather: WeatherPanel()
            case .battery: BatteryPanel()
            case .media: MediaPanel()
            case .notes: NotesPanel()
            case .timer: TimerPanel()
            case .activity: ActivityPanel()
            case .shortcuts: ShortcutsPanel()
            }
        }
        .environment(\.closePanel, close)
        .modifier(DrawnAsActive())
        .background(PanelAnchor(edge: edge))
    }
}

extension DockController {
    func open(_ widget: DockWidget, tile: DockTile, in bar: BarView) {
        guard let anchor = bar.anchor(of: tile.id) else { return }
        let panel = WidgetPanel(widget: widget, edge: edge) { [weak self] in self?.popover.close() }
        popover.show(panel, for: tile.id, from: anchor, edge: edge, on: screen(of: bar), appearance: bar.appearance)
        updateHeld()
    }
}
