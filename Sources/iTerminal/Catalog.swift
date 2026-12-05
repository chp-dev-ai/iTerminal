import AppKit

struct HostGroup: Codable, Identifiable {
    var id = UUID()
    var name: String
    var parent: UUID?
}

struct VaultKey: Codable, Identifiable {
    var id = UUID()
    var name: String
    var hasCertificate: Bool
}

struct Catalog: Codable {
    var groups: [HostGroup] = []
    var keys: [VaultKey] = []

    func contains(_ member: UUID?, in ancestor: UUID) -> Bool {
        var cursor = member
        var visited = Set<UUID>()
        while let id = cursor, visited.insert(id).inserted {
            if id == ancestor { return true }
            cursor = groups.first { $0.id == id }?.parent
        }
        return false
    }

    func title(_ group: HostGroup) -> String {
        var parts = [group.name]
        var cursor = group.parent
        var visited: Set<UUID> = [group.id]
        while let id = cursor, visited.insert(id).inserted,
              let parent = groups.first(where: { $0.id == id }) {
            parts.insert(parent.name, at: 0)
            cursor = parent.parent
        }
        return parts.joined(separator: " / ")
    }
}

struct CatalogStore {
    var file: URL { HostStore().file.deletingLastPathComponent().appendingPathComponent("catalog.json") }

    func load() throws -> Catalog {
        do {
            return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Catalog()
        }
    }

    func save(_ catalog: Catalog) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(catalog).write(to: file, options: .atomic)
    }
}

final class KeyImportField: NSScrollView {
    let editor = NSTextView()
    var onFile: ((URL) -> Void)?

    init(width: CGFloat, height: CGFloat, name: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        editor.textContainerInset = NSSize(width: 5, height: 5)
        editor.setAccessibilityLabel(name)
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.frame = bounds
        documentView = editor
        hasVerticalScroller = true
        borderType = .bezelBorder
        registerForDraggedTypes([.fileURL])
        editor.unregisterDraggedTypes()
        widthAnchor.constraint(equalToConstant: width).isActive = true
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { nil }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.availableType(from: [.fileURL]) != nil ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let file = NSURL(from: sender.draggingPasteboard) as URL?, file.isFileURL else { return false }
        onFile?(file)
        return true
    }
}

final class VaultImport: NSObject {
    private let alert = NSAlert()
    private let name = NSTextField(string: "")
    private let key = KeyImportField(width: 390, height: 110, name: L10n.text("Private Key"))
    private let publicKey = NSTextField(string: "")
    private let certificate = NSTextField(string: "")
    private let passphrase = NSSecureTextField()
    private let feedback = label("", size: 11, color: .systemRed)

    override init() {
        super.init()
        alert.messageText = L10n.text("Import SSH Key")
        alert.informativeText = L10n.text("Paste a private key or drag the key file into the field.")
        name.placeholderString = L10n.text("Shown in host settings")
        publicKey.placeholderString = L10n.text("Optional · ssh-ed25519 / ssh-rsa …")
        certificate.placeholderString = L10n.text("Optional · OpenSSH user certificate")
        passphrase.placeholderString = L10n.text("Optional · saved to Keychain")
        let pick = button(L10n.text("Choose Key File…"), symbol: "doc", target: self, action: #selector(choose))
        let grid = NSGridView(views: [
            [label(L10n.text("Name")), name], [label(L10n.text("Private Key")), key], [label(""), pick],
            [label(L10n.text("Public Key")), publicKey], [label(L10n.text("Certificate")), certificate],
            [label(L10n.text("Passphrase")), passphrase], [label(""), feedback]
        ])
        grid.columnSpacing = 12
        grid.rowSpacing = 8
        grid.column(at: 1).xPlacement = .fill
        grid.translatesAutoresizingMaskIntoConstraints = false
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 467, height: 280))
        box.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            grid.topAnchor.constraint(equalTo: box.topAnchor, constant: 5)
        ])
        alert.accessoryView = box
        alert.addButton(withTitle: L10n.text("Save to Keychain"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.window.initialFirstResponder = name
        key.onFile = { [weak self] in self?.read($0) }
    }

    @objc private func choose() {
        let panel = NSOpenPanel()
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        panel.beginSheetModal(for: alert.window) { [weak self] response in
            if response == .OK, let url = panel.url { self?.read(url) }
        }
    }

    private func read(_ url: URL) {
        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true, let size = values.fileSize, (1...65_536).contains(size) else {
                throw AppError.message(L10n.text("Choose a valid private key file."))
            }
            key.editor.string = try String(contentsOf: url, encoding: .utf8)
            if name.stringValue.isEmpty { name.stringValue = url.lastPathComponent }
            feedback.stringValue = ""
        } catch {
            feedback.stringValue = error.localizedDescription
        }
    }

    func show(in window: NSWindow, save: @escaping (VaultKey, Credential) throws -> Void) {
        alert.beginSheetModal(for: window) { [self] response in
            guard response == .alertFirstButtonReturn else { return }
            do {
                let title = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let privateText = key.editor.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let publicText = try optionalKey(publicKey.stringValue, certificate: false)
                let certificateText = try optionalKey(certificate.stringValue, certificate: true)
                guard !title.isEmpty, privateText.utf8.count <= 65_535,
                      privateText.hasPrefix("-----BEGIN "), privateText.prefix(80).contains("PRIVATE KEY-----"),
                      privateText.contains("-----END "), !privateText.contains("\0") else {
                    throw AppError.message(L10n.text("Enter a name and a complete OpenSSH or PEM private key."))
                }
                let password = passphrase.stringValue
                guard !password.contains(where: { $0.isNewline || $0 == "\0" }) else {
                    throw AppError.message(L10n.text("Passphrases cannot contain line breaks or null characters."))
                }
                try save(VaultKey(name: title, hasCertificate: certificateText != nil),
                         Credential(privateKey: Data((privateText + "\n").utf8),
                                    passphrase: password.isEmpty ? nil : password,
                                    publicKey: publicText, certificate: certificateText))
            } catch {
                feedback.stringValue = error.localizedDescription
                DispatchQueue.main.async { self.show(in: window, save: save) }
            }
        }
    }

    private func optionalKey(_ input: String, certificate: Bool) throws -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let fields = text.split(whereSeparator: \.isWhitespace)
        guard fields.count >= 2, text.utf8.count <= 65_536,
              !text.contains(where: { $0.isNewline || $0 == "\0" }),
              fields[0].hasSuffix("-cert-v01@openssh.com") == certificate,
              Data(base64Encoded: String(fields[1]))?.isEmpty == false else {
            throw AppError.message(certificate ? L10n.text("Enter a single-line OpenSSH user certificate.") : L10n.text("Enter a single-line OpenSSH public key."))
        }
        return text
    }
}
