import AppKit

/// Files dragged into an open folder, or into a folder in it.
struct GridReceiving {
    /// - target: the folder under the pointer; nil: the open one.
    var accepts: (_ files: [URL], _ target: ItemCell?) -> Bool
    var take: (_ files: [URL], _ target: ItemCell?, _ copies: Bool) -> Void
    /// Whether the open folder itself would take what is held over it.
    var isOver: (Bool) -> Void
}

extension ItemGridView {
    private func files(_ sender: NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    /// Option leaves only copying to choose from.
    private func copies(_ sender: NSDraggingInfo) -> Bool { sender.draggingSourceOperationMask.isDisjoint(with: [.move, .generic]) }

    /// The folder in it that takes the files, or whether the open one does.
    private func target(_ sender: NSDraggingInfo, _ files: [URL]) -> (folder: ItemCell?, isHere: Bool) {
        guard let receiving else { return (nil, false) }
        if let index = index(at: convert(sender.draggingLocation, from: nil)), cells[index].isFolder, cells[index].id != dragged?.id,
           receiving.accepts(files, cells[index]) { return (cells[index], false) }
        return (nil, receiving.accepts(files, nil))
    }

    func receive(_ sender: NSDraggingInfo) -> NSDragOperation {
        scrollNearEdge(convert(sender.draggingLocation, from: nil))
        let target = target(sender, files(sender))
        show(mate: target.folder?.id)
        receiving?.isOver(target.isHere)
        guard target.folder != nil || target.isHere else { return [] }
        return copies(sender) ? .copy : .move
    }

    func endReceiving() {
        show(mate: nil)
        receiving?.isOver(false)
    }

    func take(_ sender: NSDraggingInfo) -> Bool {
        let files = files(sender), target = target(sender, files)
        endReceiving()
        guard target.folder != nil || target.isHere else { return false }
        tookOwnDrop = dragged != nil
        receiving?.take(files, target.folder, copies(sender))
        return true
    }
}
