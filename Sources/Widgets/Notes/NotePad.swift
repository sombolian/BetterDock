import AppKit

/// The note: one plain text file on this Mac. Saves itself while it is written,
/// each time as a whole, so that no crash can leave half a note.
final class NotePad: ObservableObject {
    static let shared = NotePad()
    @Published var text: String { didSet { if text != oldValue { saveSoon() } } }
    /// The disk is full, or the file can't be written for another reason.
    @Published private(set) var isUnsaved = false

    let file: URL
    private var pending: DispatchWorkItem?
    private var tokens: [NSObjectProtocol] = []

    /// - store: where version 1 kept the note.
    init(file: URL = NotePad.home, store: UserDefaults = .standard) {
        self.file = file
        let saved = try? String(contentsOf: file, encoding: .utf8)
        text = saved ?? store.string(forKey: "widget.note") ?? ""
        for name in [NSApplication.willTerminateNotification, NSApplication.didResignActiveNotification] {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.saveNow() })
        }
    }

    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }

    static var home: URL {
        #if DEBUG
        if TestSamples.isActive { return URL.temporaryDirectory.appending(path: "BetterDockSample/Note.txt") }
        #endif
        return URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "BetterDock").appending(path: "Note.txt")
    }

    /// As much as a tile can show.
    var beginning: String { String(text.drop { $0.isWhitespace }.prefix(60)) }

    /// Within a second of the first change, however long the typing goes on.
    private func saveSoon() {
        guard pending == nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.save() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    /// Nothing to do when nothing changed.
    func saveNow() { if pending != nil || isUnsaved { save() } }

    private func save() {
        pending?.cancel()
        pending = nil
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            isUnsaved = false
        } catch { isUnsaved = true }
    }
}
