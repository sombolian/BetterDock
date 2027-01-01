import AppKit

/// Files dropped on a folder, on its tile or in its open view.
enum FileTransfer {
    /// A file that is already there, or a folder dropped on itself, has nowhere to go.
    static func accepts(_ files: [URL], into folder: URL) -> Bool {
        let target = ItemCell.id(folder)
        return !files.isEmpty && files.allSatisfy { file in
            file.isFileURL && ItemCell.id(file.deletingLastPathComponent()) != target && ItemCell.id(file) != target
                && !target.hasPrefix(ItemCell.id(file) + "/")
        }
    }

    /// Like Finder: moves on the same disk, copies to another, never overwrites.
    static func bring(_ files: [URL], into folder: URL, copies: Bool = false, then done: @escaping (Bool) -> Void = { if !$0 { NSSound.beep() } }) {
        guard files.allSatisfy(TestPlacement.mayTouch) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            func volume(_ url: URL) -> NSObject? { (try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject }
            let there = volume(folder)
            var worked = true
            for file in files {
                let target = folder.appendingPathComponent(file.lastPathComponent), here = volume(file)
                do {
                    if !copies, here != nil, here == there { try FileManager.default.moveItem(at: file, to: target) }
                    else { try FileManager.default.copyItem(at: file, to: target) }
                } catch { worked = false }
            }
            DispatchQueue.main.async { done(worked) }
        }
    }
}
