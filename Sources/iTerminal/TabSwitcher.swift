import AppKit

final class TabSwitcher: NSObject, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    struct Item {
        let title: String
        let symbol: String
        let distribution: LinuxDistribution?
        let select: () -> Void

        init(title: String, symbol: String, distribution: LinuxDistribution? = nil, select: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.distribution = distribution
            self.select = select
        }
    }

    let view = NSVisualEffectView()
    var onDismiss: (() -> Void)?
    private let items: [Item]
    private var results: [Item]
    private let search = NSSearchField()
    private let table = NSTableView()

    init(items: [Item]) {
        self.items = items
        results = items
        super.init()
        view.material = .popover
        view.blendingMode = .withinWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        search.placeholderString = L10n.text("Search tabs")
        search.delegate = self
        search.target = self
        search.action = #selector(activateSelection)
        let dismiss = button("", symbol: "xmark", target: self, action: #selector(close))
        dismiss.setAccessibilityLabel(L10n.text("Close tab search"))
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tab")))
        table.headerView = nil
        table.rowHeight = 34
        table.style = .inset
        table.backgroundColor = .clear
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(activateSelection)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        let header = horizontal([label(L10n.text("Jump to"), size: 13, weight: .semibold), search, dismiss])
        let stack = vertical([header, scroll], spacing: 10)
        header.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        scroll.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        pin(stack, in: view, inset: 14)
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
    }

    func focus() { view.window?.makeFirstResponder(search) }

    func numberOfRows(in tableView: NSTableView) -> Int { results.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let item = results[row]
        let icon = NSImageView(image: item.distribution?.icon
                               ?? NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil) ?? NSImage())
        if item.distribution == nil { icon.contentTintColor = .secondaryLabelColor }
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        icon.heightAnchor.constraint(equalTo: icon.widthAnchor).isActive = true
        return horizontal([icon, label(item.title), NSView()], spacing: 10)
    }

    func controlTextDidChange(_ notification: Notification) {
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        results = query.isEmpty ? items : items.filter { $0.title.localizedCaseInsensitiveContains(query) }
        table.reloadData()
        if !results.isEmpty { table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if command == #selector(NSResponder.cancelOperation(_:)) { close(); return true }
        if command == #selector(NSResponder.insertNewline(_:)) { activateSelection(); return true }
        let step: Int
        if command == #selector(NSResponder.moveDown(_:)) { step = 1 }
        else if command == #selector(NSResponder.moveUp(_:)) { step = -1 }
        else { return false }
        if !results.isEmpty {
            let row = min(results.count - 1, max(0, table.selectedRow + step))
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
        return true
    }

    @objc private func close() { onDismiss?() }

    @objc private func activateSelection() {
        guard results.indices.contains(table.selectedRow) else { return }
        let item = results[table.selectedRow]
        onDismiss?()
        item.select()
    }
}
