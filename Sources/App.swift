import AppKit
import Combine
import SwiftUI

@main
struct Main {
    /// NSApplication holds its delegate weakly.
    private static let app = BetterDockApp()

    static func main() {
        BetterApp.run(app)
    }
}

final class BetterDockApp: BetterApp {
    private let preferences = DockPreferences()
    private lazy var controller = DockController(preferences: preferences)

    private var sinks = Set<AnyCancellable>()

    override var info: AppInfo {
        AppInfo(name: "BetterDock", tagline: "Apple’s Dock, with every window of an app one click away.",
                howTo: "Click an app to open or switch to it. Point at it to see its windows.\nIt opens at login, so you always have a Dock.",
                needs: [PermissionNeed(permission: .accessibility, reason: "Switch between windows and keep them clear of the Dock."),
                        PermissionNeed(permission: .screen, reason: "Show a picture of each window.")])
    }

    override func makePages() -> [SettingsPage] { DockSettings.pages(controller) }

    /// Nobody wants to lose the Dock along with its settings.
    override var outlivesItsWindows: Bool { true }

    override func launch() {
        controller.openSettings = { [weak self] in self?.showWindow(page: $0) }
        controller.takeover.onReplaced = { [weak self] in self?.openAtLoginOnce() }
        controller.takeover.$state.receive(on: DispatchQueue.main).sink { [weak self] in
            if case .failed(let reason) = $0 { self?.explain(reason) }
        }.store(in: &sinks)
        controller.start()
        #if DEBUG
        // Tests look at one page, or don't want the window at all.
        if TestPlacement.isTest {
            let page = ProcessInfo.processInfo.environment["BETTERDOCK_PAGE"]
            DispatchQueue.main.async { [weak self] in
                guard let page else { self?.closeWindow(); return }
                self?.showWindow(page: page)
                for window in NSApp.windows where window is MainWindow { window.level = .floating; window.orderFrontRegardless() }
            }
        }
        #endif
    }

    override func permissionsChanged() {
        controller.permissionsChanged()
        openAtLoginOnce()
    }

    /// After a power cut Apple's Dock would stay hidden until someone opens
    /// BetterDock. So it opens itself. Only ever switched on once: whoever turns
    /// it off has decided.
    private func openAtLoginOnce() {
        let key = "openedAtLoginOnce"
        guard controller.takeover.state == .replaced, permissions.requiredGranted, !TestPlacement.isTest,
              Bundle.main.bundleIdentifier?.hasSuffix(".dev") == false, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        if !LoginItem.shared.isOn { LoginItem.shared.set(true) }
    }

    private func explain(_ reason: String) {
        let alert = NSAlert()
        alert.messageText = "BetterDock can’t hide Apple’s Dock, so Apple’s Dock stays."
        alert.informativeText = reason
        alert.addButton(withTitle: "Try again")
        alert.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { controller.applyAppleDock() }
    }
    override func shutdown() { controller.stop() }
}
