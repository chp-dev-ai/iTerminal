import AppKit

extension HostTagIcon {
    var title: String {
        switch self {
        case .tag: return L10n.text("Tag")
        case .star: return L10n.text("Star")
        case .cloud: return L10n.text("Cloud")
        case .lock: return L10n.text("Lock")
        case .shield: return L10n.text("Shield")
        case .hammer: return L10n.text("Hammer")
        case .globe: return L10n.text("Globe")
        case .bolt: return L10n.text("Bolt")
        case .server: return L10n.text("Server")
        case .database: return L10n.text("Database")
        }
    }

    var image: NSImage? { NSImage(systemSymbolName: rawValue, accessibilityDescription: title) }

    func makePicker(iconOnly: Bool = false) -> NSPopUpButton {
        let picker = NSPopUpButton()
        for option in Self.allCases {
            let item = NSMenuItem(title: option.title, action: nil, keyEquivalent: "")
            item.image = option.image
            item.representedObject = option.rawValue
            picker.menu?.addItem(item)
            if option == self { picker.select(item) }
        }
        if iconOnly {
            picker.isBordered = false
            picker.controlSize = .mini
            picker.imagePosition = .imageOnly
            (picker.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
            picker.widthAnchor.constraint(equalToConstant: 18).isActive = true
            picker.heightAnchor.constraint(equalToConstant: 16).isActive = true
        } else {
            picker.widthAnchor.constraint(equalToConstant: 115).isActive = true
        }
        return picker
    }
}

enum HostTagEditor {
    static func presentNewTag(in window: NSWindow, onAdd: @escaping (HostTag) -> Void) {
        let name = NSTextField()
        name.placeholderString = L10n.text("Tag name")
        name.setAccessibilityLabel(L10n.text("Tag name"))
        let icon = HostTagIcon.tag.makePicker()
        icon.setAccessibilityLabel(L10n.text("Tag Icon"))
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 330, height: 28))
        pin(horizontal([name, icon]), in: view)
        let alert = NSAlert()
        alert.messageText = L10n.text("Add Tag")
        alert.accessoryView = view
        alert.addButton(withTitle: L10n.text("Add Tag"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = name
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let value = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { return }
            let selected = (icon.selectedItem?.representedObject as? String).flatMap(HostTagIcon.init(rawValue:))
            onAdd(HostTag(name: value, icon: selected ?? .tag))
        }
    }
}
