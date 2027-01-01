import AppKit
import SwiftUI

protocol TimerAlerting: AnyObject {
    func show(minutes: Int, endedAt: Date?, again: @escaping () -> Void, stop: @escaping () -> Void)
    func hide()
}

/// Says that the time is up, in the corner where macOS shows notifications: over
/// every app, also with a hidden bar and with no permission needed. It stays
/// until it is answered and never takes the keyboard.
final class TimerAlert: TimerAlerting {
    private var panel: FloatingPanel?

    func show(minutes: Int, endedAt: Date?, again: @escaping () -> Void, stop: @escaping () -> Void) {
        hide()
        let text = Self.text(minutes: minutes, endedAt: endedAt)
        let host = FirstMouseHostingView(rootView: TimerBanner(text: text, stopTitle: endedAt == nil ? "Stop" : "OK", again: again, stop: stop).modifier(DrawnAsActive()))
        let panel = FloatingPanel(level: .statusBar)
        panel.contentView = host
        let area = NSScreen.containing(NSEvent.mouseLocation).visibleFrame, size = host.fittingSize
        let place = CGPoint(x: area.maxX - size.width, y: area.maxY - size.height)
        panel.setFrame(CGRect(origin: place, size: size), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        self.panel = panel
        NSAccessibility.post(element: panel, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    func hide() {
        guard let panel else { return }
        self.panel = nil
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.15
            panel.animator().alphaValue = 0
        } completionHandler: {
            panel.orderOut(nil)
            panel.contentView = nil
        }
    }

    static func text(minutes: Int, endedAt end: Date?, now: Date = Date(), locale: Locale = .autoupdatingCurrent,
                     zone: TimeZone = .autoupdatingCurrent) -> String {
        let length = minutes == 1 ? "1 minute" : "\(minutes) minutes"
        guard let end else { return "\(length) \(minutes == 1 ? "is" : "are") up" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let isToday = calendar.isDate(end, inSameDayAs: now)
        var style = Date.FormatStyle(date: isToday ? .omitted : .abbreviated, time: .shortened, locale: locale)
        style.timeZone = zone
        return "\(length) ended at \(end.formatted(style))"
    }
}

struct TimerBanner: View {
    var text: String
    var stopTitle = "Stop"
    var again: () -> Void
    var stop: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "timer").font(.system(size: 20, weight: .medium)).foregroundStyle(Paint.orange).accessibilityHidden(true)
            Text(text).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize().padding(.trailing, 8)
            Button("Repeat", action: again).systemGlassButton()
            Button(stopTitle, action: stop).systemGlassProminent()
        }
        .padding(.leading, 16).padding(.trailing, 12).frame(height: 52)
        .glassBar()
        .padding(14)
    }
}
