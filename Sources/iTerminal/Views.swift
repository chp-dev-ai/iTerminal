import AppKit

func vertical(_ views: [NSView], spacing: CGFloat = 10) -> NSStackView {
    let stack = NSStackView(views: views)
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = spacing
    return stack
}

func horizontal(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
    let stack = NSStackView(views: views)
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = spacing
    return stack
}

func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular,
           color: NSColor = .labelColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    return field
}

func button(_ title: String, symbol: String? = nil, target: AnyObject, action: Selector) -> NSButton {
    let view = NSButton(title: title, target: target, action: action)
    view.bezelStyle = .rounded
    if let symbol {
        view.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        view.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
    }
    return view
}

extension LinuxDistribution {
    private static let icons = Dictionary(uniqueKeysWithValues: allCases.compactMap { distribution in
        distribution.loadIcon().map { (distribution, $0) }
    })

    var icon: NSImage? { Self.icons[self] }

    private var iconAsset: String {
        switch self {
        case .openEuler: return "openeuler.png"
        case .kylin: return "kylin.png"
        case .ubuntu: return "ubuntu.svg"
        case .centos: return "centos.svg"
        case .oracle: return "oraclelinux.png"
        case .debian: return "debian.svg"
        case .uos: return "uos.png"
        case .rocky: return "rockylinux.svg"
        case .rhel: return "redhat.svg"
        case .arch: return "archlinux.svg"
        case .openSUSE: return "opensuse.svg"
        case .alma: return "almalinux.svg"
        }
    }

    private func loadIcon() -> NSImage? {
        guard let url = Bundle.main.url(forResource: iconAsset, withExtension: nil, subdirectory: "LinuxDistributions"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.size = NSSize(width: 24, height: 24)
        image.accessibilityDescription = title
        return image
    }
}

func pin(_ child: NSView, in parent: NSView, inset: CGFloat = 0) {
    child.translatesAutoresizingMaskIntoConstraints = false
    parent.addSubview(child)
    NSLayoutConstraint.activate([
        child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: inset),
        child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -inset),
        child.topAnchor.constraint(equalTo: parent.topAnchor, constant: inset),
        child.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -inset)
    ])
}

func showError(_ error: Error, in window: NSWindow?) {
    let alert = NSAlert()
    alert.messageText = L10n.text("Operation Failed")
    alert.informativeText = error.localizedDescription
    alert.addButton(withTitle: L10n.text("Dismiss"))
    if let window {
        alert.beginSheetModal(for: window)
    } else {
        alert.runModal()
    }
}

struct HostUpdate {
    var host: Host
    var credential: Credential?
    var reuseCredential: Bool
}

private final class HostEditorForm: NSView {
    override var isFlipped: Bool { true }
}

final class HostEditor: NSObject {
    private let original: Host
    let view = NSView()
    var onSave: ((HostUpdate, Bool) throws -> Void)?
    var onCancel: (() -> Void)?
    private let name = NSTextField()
    private let address = NSTextField()
    private let account = NSTextField()
    private let port = NSTextField()
    private let jump = NSPopUpButton()
    private let choice = NSPopUpButton()
    private let vault = NSPopUpButton()
    private let keys: [VaultKey]
    private let groups: [(id: UUID, title: String)]
    private let group = NSPopUpButton()
    private let distribution = NSPopUpButton()
    private let secret = NSSecureTextField()
    private let remember = NSButton(checkboxWithTitle: L10n.text("Save to Keychain"), target: nil, action: nil)
    private let pick = NSButton()
    private let fileLabel = label("", size: 11, color: .secondaryLabelColor)
    private let feedback = label("", size: 12, color: .systemRed)
    private var chosenFile: URL?

    init(host: Host, editing: Bool, keys: [VaultKey], groups: [(UUID, String)], hosts: [Host]) {
        self.groups = groups
        self.keys = keys
        original = host
        super.init()
        name.stringValue = host.name
        address.stringValue = host.address
        account.stringValue = host.user
        port.stringValue = host.port.map(String.init) ?? ""
        name.placeholderString = L10n.text("Optional")
        address.placeholderString = L10n.text("Hostname, IP, or SSH alias")
        account.placeholderString = L10n.text("Use OpenSSH settings")
        port.placeholderString = L10n.text("Use OpenSSH settings")
        [name, address, account, port, secret].forEach {
            $0.isEditable = true
            $0.isBezeled = true
            $0.drawsBackground = true
            $0.font = .systemFont(ofSize: 13)
        }
        group.addItem(withTitle: L10n.text("Ungrouped"))
        for entry in self.groups { group.addItem(withTitle: entry.title) }
        group.selectItem(at: self.groups.firstIndex { $0.id == host.groupID }.map { $0 + 1 } ?? 0)
        let jumpCandidates = hosts.filter { candidate in
            var target = host
            target.jumpHostID = candidate.id
            return (try? target.jumpHosts(in: hosts)) != nil
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let jumpLabel = L10n.text("Jump Host")
        jump.setAccessibilityLabel(jumpLabel)
        jump.addItem(withTitle: L10n.text("Use OpenSSH settings"))
        let candidatesByTitle = Dictionary(grouping: jumpCandidates, by: \.title)
        for candidate in jumpCandidates {
            let showsAddress = candidate.name.isEmpty || candidate.name == candidate.address
                || candidatesByTitle[candidate.title, default: []].count > 1
            let title = showsAddress ? candidate.destination : candidate.title
            let item = NSMenuItem(title: Self.compactJumpTitle(title), action: nil, keyEquivalent: "")
            item.representedObject = candidate.id
            item.toolTip = candidate.detail
            jump.menu?.addItem(item)
        }
        if let id = host.jumpHostID {
            if let item = jump.itemArray.first(where: { ($0.representedObject as? UUID) == id }) {
                jump.select(item)
            } else {
                jump.addItem(withTitle: L10n.text("Unavailable Jump Host"))
                let index = jump.numberOfItems - 1
                jump.item(at: index)?.representedObject = id
                jump.selectItem(at: index)
            }
        } else {
            jump.selectItem(at: 0)
        }
        jump.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        distribution.addItem(withTitle: L10n.text("Auto-Detect"))
        for system in LinuxDistribution.allCases {
            distribution.addItem(withTitle: system.title)
            distribution.item(at: distribution.numberOfItems - 1)?.image = system.icon
        }
        distribution.selectItem(at: LinuxDistribution.allCases.firstIndex { $0 == host.linuxDistribution }.map { $0 + 1 } ?? 0)
        choice.addItems(withTitles: Authentication.allCases.map(\.title))
        choice.selectItem(at: Authentication.allCases.firstIndex(of: host.authentication) ?? 0)
        choice.target = self
        choice.action = #selector(updateFields)
        vault.addItem(withTitle: L10n.text("Import for This Host"))
        for key in keys {
            vault.menu?.addItem(withTitle: key.name, action: nil, keyEquivalent: "")
        }
        vault.selectItem(at: keys.firstIndex { $0.id == host.vaultKeyID }.map { $0 + 1 } ?? 0)
        vault.target = self
        vault.action = #selector(updateFields)
        pick.title = L10n.text("Choose Key File…")
        pick.bezelStyle = .rounded
        pick.target = self
        pick.action = #selector(chooseFile)
        remember.state = host.secretID == nil ? .off : .on
        remember.target = self
        remember.action = #selector(updateFields)

        let fileRow = horizontal([pick, fileLabel])
        let grid = NSGridView(views: [
            [label(L10n.text("Address"), size: 12, weight: .semibold), NSView()],
            [label(L10n.text("Host")), address], [label(L10n.text("Port")), port],
            [label(jumpLabel), jump],
            [label(L10n.text("General"), size: 12, weight: .semibold), NSView()],
            [label(L10n.text("Name")), name],
            [label(L10n.text("Group")), group],
            [label(L10n.text("OS Icon")), distribution],
            [label(L10n.text("Credentials"), size: 12, weight: .semibold), NSView()],
            [label(L10n.text("Username")), account],
            [label(L10n.text("Authentication")), choice],
            [label(L10n.text("Shared Key")), vault],
            [label(L10n.text("Private Key")), fileRow],
            [label(L10n.text("Secret")), secret], [label(""), remember], [label(""), feedback]
        ])
        grid.columnSpacing = 12
        grid.rowSpacing = 7
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .leading
        grid.column(at: 0).width = 100
        grid.column(at: 1).xPlacement = .fill
        fileLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 78).isActive = true
        let form = HostEditorForm()
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = form
        form.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            form.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            form.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            form.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor)
        ])
        pin(grid, in: form, inset: 0)
        let heading = label(editing ? L10n.text("Edit Host") : L10n.text("Add Host"), size: 17, weight: .semibold)
        let close = button("", symbol: "xmark", target: self, action: #selector(cancel))
        close.setAccessibilityLabel(L10n.text("Close host editor"))
        let actions = horizontal([NSView(), button(L10n.text("Cancel"), target: self, action: #selector(cancel)),
                                  button(L10n.text("Save"), target: self, action: #selector(commit)),
                                  button(L10n.text("Connect"), target: self, action: #selector(connect))])
        let header = horizontal([heading, NSView(), close])
        let line = NSBox()
        line.boxType = .separator
        let stack = vertical([header, line, scroll, actions], spacing: 14)
        for row in [header, line, scroll, actions] {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12)
        ])
        updateFields()
    }

    private static func compactJumpTitle(_ title: String) -> String {
        let font = [NSAttributedString.Key.font: NSFont.menuFont(ofSize: 0)]
        let maximumWidth: CGFloat = 160
        var visible = String(title.prefix(48))
        if visible == title, visible.size(withAttributes: font).width <= maximumWidth { return title }
        while (visible + "…").size(withAttributes: font).width > maximumWidth {
            visible.removeLast()
        }
        return visible + "…"
    }

    func focus() { view.window?.makeFirstResponder(address) }

    @objc private func commit() { submit(andConnect: false) }

    @objc private func connect() { submit(andConnect: true) }

    private func submit(andConnect: Bool) {
        do {
            try onSave?(update(), andConnect)
        } catch {
            feedback.stringValue = error.localizedDescription
            feedback.toolTip = error.localizedDescription
        }
    }

    @objc private func cancel() { onCancel?() }

    private var authentication: Authentication {
        Authentication.allCases[max(0, choice.indexOfSelectedItem)]
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.title = L10n.text("Choose SSH Private Key")
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        guard let window = view.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            self?.chosenFile = panel.url
            self?.updateFields()
        }
    }

    @objc private func updateFields() {
        let shared = authentication == .importedKey && vault.indexOfSelectedItem > 0
        vault.isEnabled = authentication == .importedKey && !keys.isEmpty
        let key = authentication == .localKey || (authentication == .importedKey && !shared)
        let needsSecret = key || authentication == .password
        remember.title = key ? L10n.text("Save passphrase in Keychain") : L10n.text("Save password in Keychain")
        pick.isEnabled = key
        remember.isEnabled = needsSecret
        secret.isEnabled = needsSecret && remember.state == .on
        let previousSecret = authentication == original.authentication && original.secretID != nil
        if !needsSecret {
            secret.placeholderString = L10n.text("Uses SSH config and agent")
        } else if previousSecret && chosenFile == nil {
            secret.placeholderString = L10n.text("Blank keeps saved credential")
        } else {
            secret.placeholderString = authentication == .password ? L10n.text("SSH password") : L10n.text("Passphrase (optional)")
        }
        if !key {
            fileLabel.stringValue = "—"
        } else if let chosenFile {
            fileLabel.stringValue = chosenFile.lastPathComponent
        } else if authentication == .localKey, let path = original.identityPath {
            fileLabel.stringValue = (path as NSString).lastPathComponent
        } else if authentication == .importedKey, original.authentication == .importedKey, original.secretID != nil {
            fileLabel.stringValue = L10n.text("In Keychain")
        } else {
            fileLabel.stringValue = L10n.text("None selected")
        }
    }

    private func update() throws -> HostUpdate {
        var host = original
        host.name = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        host.address = address.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        host.user = account.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let portText = port.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        host.port = portText.isEmpty ? nil : Int(portText)
        host.jumpHostID = jump.selectedItem?.representedObject as? UUID
        if !portText.isEmpty && host.port == nil { throw AppError.message(L10n.text("The port must be between 1 and 65535.")) }
        host.authentication = authentication
        let groupIndex = group.indexOfSelectedItem - 1
        host.groupID = groups.indices.contains(groupIndex) ? groups[groupIndex].id : nil
        let distributionIndex = distribution.indexOfSelectedItem - 1
        host.linuxDistribution = LinuxDistribution.allCases.indices.contains(distributionIndex)
            ? LinuxDistribution.allCases[distributionIndex] : nil
        host.identityPath = nil
        host.vaultKeyID = nil
        try host.validate()
        let keyIndex = vault.indexOfSelectedItem - 1
        if authentication == .importedKey, keys.indices.contains(keyIndex) {
            host.vaultKeyID = keys[keyIndex].id
            return HostUpdate(host: host, credential: nil, reuseCredential: false)
        }

        let sameTarget = original.address == host.address && original.user == host.user && original.port == host.port
        let sameMethod = original.authentication == host.authentication
        let existingID = sameTarget && sameMethod && chosenFile == nil ? original.secretID : nil
        let keep = remember.state == .on
        let typed = secret.stringValue.isEmpty ? nil : secret.stringValue
        if let typed, typed.contains(where: { $0.isNewline || $0 == "\0" }) {
            throw AppError.message(L10n.text("SSH credentials cannot contain line breaks or null characters."))
        }
        if authentication == .localKey {
            guard let path = chosenFile?.path ?? original.identityPath else {
                throw AppError.message(L10n.text("Choose a local private key file."))
            }
            host.identityPath = path
        }
        // An unchanged credential can be preserved without accessing the login keychain.
        if keep, typed == nil, existingID != nil, authentication != .automatic {
            return HostUpdate(host: host, credential: nil, reuseCredential: true)
        }

        var updated: Credential?
        switch authentication {
        case .automatic:
            break
        case .password:
            if keep {
                guard let password = typed else { throw AppError.message(L10n.text("Enter the password to save.")) }
                updated = Credential(password: password)
            }
        case .localKey:
            if keep, let typed { updated = Credential(passphrase: typed) }
        case .importedKey:
            let key: Data
            if let chosenFile {
                let values = try chosenFile.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true, let size = values.fileSize, (1...65_536).contains(size) else {
                    throw AppError.message(L10n.text("Choose a valid SSH private key file."))
                }
                key = try Data(contentsOf: chosenFile)
                guard String(decoding: key.prefix(100), as: UTF8.self).contains("PRIVATE KEY-----") else {
                    throw AppError.message(L10n.text("Choose a private key file in OpenSSH or PEM format."))
                }
                updated = Credential(privateKey: key, passphrase: keep ? typed : nil)
            } else {
                guard let existingID, var existing = try Keychain.read(existingID), existing.privateKey != nil else {
                    throw AppError.message(L10n.text("Choose the private key file to import again."))
                }
                existing.passphrase = keep ? typed : nil
                updated = existing
            }
        }
        return HostUpdate(host: host, credential: updated, reuseCredential: false)
    }
}
