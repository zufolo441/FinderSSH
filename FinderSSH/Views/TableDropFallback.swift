import AppKit
import SwiftUI

/// La tabella di SwiftUI accetta i rilasci solo sopra le righe che li gestiscono: nella parte vuota
/// e tra una riga e l'altra li rifiuta, e non li passa nemmeno alla vista che la contiene.
/// Messo come sfondo di una `Table`, trova la tabella AppKit sottostante e, quando SwiftUI rifiuta
/// un rilascio di file, lo accetta come rilascio sull'intera tabella (che si evidenzia come nel Finder).
struct TableDropFallback: NSViewRepresentable {
    let onDrop: @MainActor ([DropPayload]) -> Void

    func makeCoordinator() -> TableDropProxy { TableDropProxy() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        install(from: view, proxy: context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        install(from: view, proxy: context.coordinator)
    }

    private func install(from view: NSView, proxy: TableDropProxy) {
        proxy.onDrop = onDrop
        // La tabella non è un antenato di questa vista: è quella che ne occupa lo stesso spazio.
        DispatchQueue.main.async { [weak view] in
            guard let view, let table = Self.table(alignedWith: view) else { return }
            proxy.attach(to: table)
        }
    }

    /// La tabella (in uno scroll view) che contiene il centro di questa vista; se più d'una, la più piccola.
    private static func table(alignedWith view: NSView) -> NSTableView? {
        guard let window = view.window, let root = window.contentView else { return nil }
        let frame = view.convert(view.bounds, to: nil)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        var best: (table: NSTableView, area: CGFloat)?
        var stack: [NSView] = [root]
        while let current = stack.popLast() {
            if let scroll = current as? NSScrollView, let table = scroll.documentView as? NSTableView {
                let other = scroll.convert(scroll.bounds, to: nil)
                let area = other.width * other.height
                if other.contains(center), area < (best?.area ?? .infinity) { best = (table, area) }
            }
            stack.append(contentsOf: current.subviews)
        }
        return best?.table
    }
}

/// Si mette al posto della sorgente dati della tabella e inoltra tutto a quella di SwiftUI,
/// tranne i rilasci che SwiftUI rifiuta.
@MainActor
final class TableDropProxy: NSObject, NSTableViewDataSource, NSOutlineViewDataSource {
    var onDrop: @MainActor ([DropPayload]) -> Void = { _ in }
    /// La sorgente dati di SwiftUI (la tabella tiene solo un riferimento debole a quella attuale).
    private var original: (any NSTableViewDataSource)?
    private static var associationKey: UInt8 = 0
    /// Vero se il rilascio in corso è gestito qui.
    private var takingOver = false

    func attach(to table: NSTableView) {
        guard let current = table.dataSource, current !== self else { return }
        original = current
        // La tabella non trattiene la sorgente dati: la si lega a lei, così vive quanto lei.
        objc_setAssociatedObject(table, &Self.associationKey, self, .OBJC_ASSOCIATION_RETAIN)
        // SwiftUI usa una tabella a struttura anche per gli elenchi semplici.
        if let outline = table as? NSOutlineView {
            outline.dataSource = self
        } else {
            table.dataSource = self
        }
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (original?.responds(to: selector) ?? false)
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        original
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        original?.numberOfRows?(in: tableView) ?? 0
    }

    func tableView(_ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        let result = original?.tableView?(tableView, validateDrop: info, proposedRow: row,
                                          proposedDropOperation: operation) ?? []
        if !result.isEmpty {
            takingOver = false
            return result
        }
        guard Self.hasFiles(info.draggingPasteboard) else {
            takingOver = false
            return []
        }
        takingOver = true
        tableView.setDropRow(-1, dropOperation: .on)
        let mask = info.draggingSourceOperationMask
        return mask.contains(.copy) ? .copy : mask.contains(.move) ? .move : .generic
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: any NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        guard takingOver else {
            return original?.tableView?(tableView, acceptDrop: info, row: row, dropOperation: dropOperation) ?? false
        }
        return acceptFiles(info)
    }

    /// Consegna i file del rilascio, gestito qui, alla cartella aperta.
    private func acceptFiles(_ info: any NSDraggingInfo) -> Bool {
        takingOver = false
        let pasteboard = info.draggingPasteboard
        let onDrop = self.onDrop
        // File del Mac: l'indirizzo dell'originale.
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            onDrop(urls.map { .local($0) })
            return true
        }
        // File promessi (trascinati da Finder SSH o da altre app): si fanno scrivere in una cartella temporanea.
        guard let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
              !receivers.isEmpty else { return false }
        let dir = BrowserModel.dragDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let queue = OperationQueue()
        let group = DispatchGroup()
        let lock = NSLock()
        var payloads: [DropPayload] = []
        for receiver in receivers {
            // Il blocco viene chiamato una volta per ogni file promesso.
            let count = max(receiver.fileNames.count, 1)
            for _ in 0..<count { group.enter() }
            var pending = count
            receiver.receivePromisedFiles(atDestination: dir, options: [:], operationQueue: queue) { url, error in
                lock.lock()
                if error == nil, let payload = try? DropPayload.received(url) { payloads.append(payload) }
                let leave = pending > 0
                pending -= 1
                lock.unlock()
                if leave { group.leave() }
            }
        }
        group.notify(queue: .main) {
            lock.lock(); let received = payloads; lock.unlock()
            if !received.isEmpty { MainActor.assumeIsolated { onDrop(received) } }
        }
        return true
    }

    // MARK: - Tabella a struttura

    private var outlineOriginal: (any NSOutlineViewDataSource)? { original as? any NSOutlineViewDataSource }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        outlineOriginal?.outlineView?(outlineView, numberOfChildrenOfItem: item) ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        outlineOriginal?.outlineView?(outlineView, child: index, ofItem: item) ?? NSNull()
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        outlineOriginal?.outlineView?(outlineView, isItemExpandable: item) ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, validateDrop info: any NSDraggingInfo,
                     proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
        let result = outlineOriginal?.outlineView?(outlineView, validateDrop: info, proposedItem: item,
                                                   proposedChildIndex: index) ?? []
        if !result.isEmpty {
            takingOver = false
            return result
        }
        guard Self.hasFiles(info.draggingPasteboard) else {
            takingOver = false
            return []
        }
        takingOver = true
        // Rilascio sull'intero elenco: lo evidenzia tutto.
        outlineView.setDropItem(nil, dropChildIndex: NSOutlineViewDropOnItemIndex)
        let mask = info.draggingSourceOperationMask
        return mask.contains(.copy) ? .copy : mask.contains(.move) ? .move : .generic
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: any NSDraggingInfo,
                     item: Any?, childIndex index: Int) -> Bool {
        guard takingOver else {
            return outlineOriginal?.outlineView?(outlineView, acceptDrop: info, item: item, childIndex: index) ?? false
        }
        return acceptFiles(info)
    }

    private static func hasFiles(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            || pasteboard.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil)
    }
}
