import Foundation

/// Tells when something is added to, removed from or renamed in a few folders.
/// The system reports it. Nothing runs in between.
final class FolderWatcher {
    private let folders: [URL]
    private let changed: () -> Void
    private var sources: [DispatchSourceFileSystemObject] = []
    private var pending: DispatchWorkItem?

    init(_ folders: [URL], changed: @escaping () -> Void) {
        self.folders = folders
        self.changed = changed
        watch()
    }

    deinit { stop() }

    private func watch() {
        for folder in folders {
            let file = open(folder.path, O_EVTONLY)
            guard file >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: file, eventMask: [.write, .rename, .delete, .revoke],
                                                                   queue: .main)
            source.setEventHandler { [weak self, weak source] in
                // A folder that was replaced needs a new look at the same path.
                self?.report(again: source?.data.isDisjoint(with: [.rename, .delete, .revoke]) == false)
            }
            source.setCancelHandler { close(file) }
            source.resume()
            sources.append(source)
        }
    }

    /// A copy or an update is many events in a row. One report follows them.
    private func report(again: Bool) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if again { self.stop(); self.watch() }
            self.changed()
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func stop() {
        pending?.cancel()
        sources.forEach { $0.cancel() }
        sources = []
    }
}
