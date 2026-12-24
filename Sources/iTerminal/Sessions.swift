import AppKit
import SwiftTerm
import UniformTypeIdentifiers

enum SessionKind {
    case ssh, sftp, local

    var title: String {
        switch self {
        case .ssh: return "SSH"
        case .sftp: return "SFTP"
        case .local: return L10n.text("Local Terminal")
        }
    }

    var symbol: String { self == .sftp ? "folder" : "terminal" }
}

enum TerminalScrollback: Int, CaseIterable {
    case compact = 1_000
    case extended = 2_000

    private static let preferenceKey = "terminalScrollbackLines"

    static var selected: Self {
        get { Self(rawValue: UserDefaults.standard.integer(forKey: preferenceKey)) ?? .compact }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey) }
    }
}

enum TerminalFontSize {
    static let defaultSize = 13
    static let range = 9...32
    private static let preferenceKey = "terminalFontSize"

    static var selected: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: preferenceKey)
            return stored > 0 ? clamp(stored) : defaultSize
        }
        set {
            UserDefaults.standard.set(clamp(newValue), forKey: preferenceKey)
        }
    }

    static var font: NSFont {
        .monospacedSystemFont(ofSize: CGFloat(selected), weight: .regular)
    }

    static func clamp(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

enum TerminalTheme: String, CaseIterable {
    case defaultTheme = "default"
    case ocean = "ocean"
    case forest = "forest"
    case warm = "warm"
    case dracula = "dracula"
    case nord = "nord"
    case tokyoNight = "tokyoNight"
    case solarized = "solarized"
    case monokai = "monokai"
    case catppuccin = "catppuccin"

    private static let preferenceKey = "appTheme"

    static var selected: Self {
        get { UserDefaults.standard.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .defaultTheme }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey) }
    }

    var title: String {
        switch self {
        case .defaultTheme: return L10n.text("Default")
        case .ocean: return L10n.text("Ocean")
        case .forest: return L10n.text("Forest")
        case .warm: return L10n.text("Warm")
        case .dracula: return L10n.text("Dracula")
        case .nord: return L10n.text("Nord")
        case .tokyoNight: return L10n.text("Tokyo Night")
        case .solarized: return L10n.text("Solarized")
        case .monokai: return L10n.text("Monokai")
        case .catppuccin: return L10n.text("Catppuccin")
        }
    }

    func colors(dark: Bool) -> (background: NSColor, foreground: NSColor) {
        switch (self, dark) {
        case (.defaultTheme, true):
            return (NSColor(srgbRed: 0.087, green: 0.105, blue: 0.155, alpha: 1),
                    NSColor(srgbRed: 0.86, green: 0.91, blue: 0.90, alpha: 1))
        case (.defaultTheme, false):
            return (NSColor(srgbRed: 0.955, green: 0.965, blue: 0.985, alpha: 1),
                    NSColor(srgbRed: 0.13, green: 0.20, blue: 0.18, alpha: 1))
        case (.ocean, true):
            return (NSColor(srgbRed: 0.06, green: 0.11, blue: 0.18, alpha: 1),
                    NSColor(srgbRed: 0.82, green: 0.92, blue: 0.98, alpha: 1))
        case (.ocean, false):
            return (NSColor(srgbRed: 0.93, green: 0.96, blue: 0.99, alpha: 1),
                    NSColor(srgbRed: 0.08, green: 0.18, blue: 0.30, alpha: 1))
        case (.forest, true):
            return (NSColor(srgbRed: 0.07, green: 0.12, blue: 0.10, alpha: 1),
                    NSColor(srgbRed: 0.85, green: 0.94, blue: 0.87, alpha: 1))
        case (.forest, false):
            return (NSColor(srgbRed: 0.94, green: 0.97, blue: 0.94, alpha: 1),
                    NSColor(srgbRed: 0.10, green: 0.24, blue: 0.15, alpha: 1))
        case (.warm, true):
            return (NSColor(srgbRed: 0.14, green: 0.11, blue: 0.10, alpha: 1),
                    NSColor(srgbRed: 0.95, green: 0.90, blue: 0.82, alpha: 1))
        case (.warm, false):
            return (NSColor(srgbRed: 0.98, green: 0.96, blue: 0.92, alpha: 1),
                    NSColor(srgbRed: 0.24, green: 0.17, blue: 0.12, alpha: 1))
        case (.dracula, true):
            return (NSColor(srgbRed: 0.157, green: 0.165, blue: 0.212, alpha: 1),
                    NSColor(srgbRed: 0.973, green: 0.973, blue: 0.949, alpha: 1))
        case (.dracula, false):
            return (NSColor(srgbRed: 0.973, green: 0.969, blue: 0.992, alpha: 1),
                    NSColor(srgbRed: 0.20, green: 0.18, blue: 0.28, alpha: 1))
        case (.nord, true):
            return (NSColor(srgbRed: 0.180, green: 0.204, blue: 0.251, alpha: 1),
                    NSColor(srgbRed: 0.847, green: 0.871, blue: 0.914, alpha: 1))
        case (.nord, false):
            return (NSColor(srgbRed: 0.925, green: 0.937, blue: 0.957, alpha: 1),
                    NSColor(srgbRed: 0.180, green: 0.204, blue: 0.251, alpha: 1))
        case (.tokyoNight, true):
            return (NSColor(srgbRed: 0.102, green: 0.106, blue: 0.149, alpha: 1),
                    NSColor(srgbRed: 0.753, green: 0.792, blue: 0.961, alpha: 1))
        case (.tokyoNight, false):
            return (NSColor(srgbRed: 0.835, green: 0.839, blue: 0.859, alpha: 1),
                    NSColor(srgbRed: 0.204, green: 0.231, blue: 0.345, alpha: 1))
        case (.solarized, true):
            return (NSColor(srgbRed: 0.0, green: 0.169, blue: 0.212, alpha: 1),
                    NSColor(srgbRed: 0.514, green: 0.580, blue: 0.588, alpha: 1))
        case (.solarized, false):
            return (NSColor(srgbRed: 0.992, green: 0.965, blue: 0.890, alpha: 1),
                    NSColor(srgbRed: 0.396, green: 0.482, blue: 0.514, alpha: 1))
        case (.monokai, true):
            return (NSColor(srgbRed: 0.153, green: 0.157, blue: 0.133, alpha: 1),
                    NSColor(srgbRed: 0.973, green: 0.973, blue: 0.949, alpha: 1))
        case (.monokai, false):
            return (NSColor(srgbRed: 0.980, green: 0.980, blue: 0.961, alpha: 1),
                    NSColor(srgbRed: 0.153, green: 0.157, blue: 0.133, alpha: 1))
        case (.catppuccin, true):
            return (NSColor(srgbRed: 0.118, green: 0.118, blue: 0.180, alpha: 1),
                    NSColor(srgbRed: 0.804, green: 0.839, blue: 0.957, alpha: 1))
        case (.catppuccin, false):
            return (NSColor(srgbRed: 0.937, green: 0.945, blue: 0.961, alpha: 1),
                    NSColor(srgbRed: 0.298, green: 0.310, blue: 0.412, alpha: 1))
        }
    }

    var paletteDots: [NSColor] {
        switch self {
        case .defaultTheme:
            return [.systemRed, .systemGreen, .systemOrange, .systemBlue, .systemPurple, .systemTeal]
        case .ocean:
            return [.systemTeal, .systemBlue, .systemIndigo, .systemCyan, .systemMint, .systemPurple]
        case .forest:
            return [.systemGreen, .systemMint, .systemTeal, .systemYellow, .systemOrange, .systemBrown]
        case .warm:
            return [.systemRed, .systemOrange, .systemYellow, .systemPink, .systemBrown, .systemIndigo]
        case .dracula:
            return [
                NSColor(srgbRed: 1.0, green: 0.333, blue: 0.333, alpha: 1),
                NSColor(srgbRed: 0.314, green: 0.980, blue: 0.482, alpha: 1),
                NSColor(srgbRed: 0.945, green: 0.980, blue: 0.549, alpha: 1),
                NSColor(srgbRed: 0.741, green: 0.576, blue: 0.976, alpha: 1),
                NSColor(srgbRed: 1.0, green: 0.475, blue: 0.776, alpha: 1),
                NSColor(srgbRed: 0.545, green: 0.914, blue: 0.992, alpha: 1)
            ]
        case .nord:
            return [
                NSColor(srgbRed: 0.749, green: 0.380, blue: 0.416, alpha: 1),
                NSColor(srgbRed: 0.639, green: 0.745, blue: 0.549, alpha: 1),
                NSColor(srgbRed: 0.922, green: 0.796, blue: 0.545, alpha: 1),
                NSColor(srgbRed: 0.506, green: 0.631, blue: 0.757, alpha: 1),
                NSColor(srgbRed: 0.706, green: 0.557, blue: 0.678, alpha: 1),
                NSColor(srgbRed: 0.533, green: 0.753, blue: 0.816, alpha: 1)
            ]
        case .tokyoNight:
            return [
                NSColor(srgbRed: 0.969, green: 0.463, blue: 0.557, alpha: 1),
                NSColor(srgbRed: 0.620, green: 0.808, blue: 0.416, alpha: 1),
                NSColor(srgbRed: 0.878, green: 0.686, blue: 0.408, alpha: 1),
                NSColor(srgbRed: 0.478, green: 0.635, blue: 0.969, alpha: 1),
                NSColor(srgbRed: 0.733, green: 0.604, blue: 0.969, alpha: 1),
                NSColor(srgbRed: 0.490, green: 0.812, blue: 1.0, alpha: 1)
            ]
        case .solarized:
            return [
                NSColor(srgbRed: 0.863, green: 0.196, blue: 0.184, alpha: 1),
                NSColor(srgbRed: 0.522, green: 0.600, blue: 0.0, alpha: 1),
                NSColor(srgbRed: 0.710, green: 0.537, blue: 0.0, alpha: 1),
                NSColor(srgbRed: 0.149, green: 0.545, blue: 0.824, alpha: 1),
                NSColor(srgbRed: 0.424, green: 0.443, blue: 0.769, alpha: 1),
                NSColor(srgbRed: 0.165, green: 0.631, blue: 0.596, alpha: 1)
            ]
        case .monokai:
            return [
                NSColor(srgbRed: 0.976, green: 0.149, blue: 0.447, alpha: 1),
                NSColor(srgbRed: 0.651, green: 0.886, blue: 0.180, alpha: 1),
                NSColor(srgbRed: 0.902, green: 0.859, blue: 0.455, alpha: 1),
                NSColor(srgbRed: 0.400, green: 0.851, blue: 0.937, alpha: 1),
                NSColor(srgbRed: 0.682, green: 0.506, blue: 1.0, alpha: 1),
                NSColor(srgbRed: 0.992, green: 0.592, blue: 0.122, alpha: 1)
            ]
        case .catppuccin:
            return [
                NSColor(srgbRed: 0.953, green: 0.545, blue: 0.659, alpha: 1),
                NSColor(srgbRed: 0.651, green: 0.890, blue: 0.631, alpha: 1),
                NSColor(srgbRed: 0.976, green: 0.886, blue: 0.686, alpha: 1),
                NSColor(srgbRed: 0.537, green: 0.706, blue: 0.980, alpha: 1),
                NSColor(srgbRed: 0.796, green: 0.651, blue: 0.969, alpha: 1),
                NSColor(srgbRed: 0.580, green: 0.886, blue: 0.835, alpha: 1)
            ]
        }
    }
}

enum TerminalCursorPreference {
    private static let preferenceKey = "terminalCursorStyle"

    static var selected: CursorStyle {
        get {
            UserDefaults.standard.string(forKey: preferenceKey).flatMap(CursorStyle.init(tagName:)) ?? .blinkBar
        }
        set {
            UserDefaults.standard.set(newValue.tagName, forKey: preferenceKey)
        }
    }
}

enum TerminalBellPreference {
    private static let preferenceKey = "terminalBellEnabled"

    static var enabled: Bool {
        get {
            UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: preferenceKey)
        }
    }
}

protocol SessionView: AnyObject {
    var view: NSView { get }
    func start(_ session: SSHSession)
    func stop()
    func focus()
    func updateAppearance()
    func updateFont()
}

private struct ANSIEscapeStripper {
    private enum State { case ground, escape, csi, osc, oscEscape }
    private var state: State = .ground

    mutating func process(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
        var output = [UInt8]()
        output.reserveCapacity(bytes.count)
        for byte in bytes {
            switch state {
            case .ground:
                if byte == 0x1B {
                    state = .escape
                } else if byte == 0x0D || byte == 0x07 {
                    continue
                } else {
                    output.append(byte)
                }
            case .escape:
                if byte == 0x5B { // '['
                    state = .csi
                } else if byte == 0x5D { // ']'
                    state = .osc
                } else if byte == 0x28 || byte == 0x29 || byte == 0x2A || byte == 0x2B {
                    // Character set selection, consume next byte via simple escape fallback
                    state = .ground
                } else {
                    state = .ground
                }
            case .csi:
                if byte >= 0x40 && byte <= 0x7E {
                    state = .ground
                }
            case .osc:
                if byte == 0x07 {
                    state = .ground
                } else if byte == 0x1B {
                    state = .oscEscape
                }
            case .oscEscape:
                state = byte == 0x5C ? .ground : .osc
            }
        }
        return output
    }
}

private final class TerminalOutputLogger {
    let url: URL
    private let fileHandle: FileHandle
    private let queue = DispatchQueue(label: "com.iterminal.native.output-logger", qos: .utility)
    private var stripper = ANSIEscapeStripper()
    private var closed = false
    var onError: ((Error) -> Void)?

    init(url: URL) throws {
        self.url = url
        if !FileManager.default.createFile(atPath: url.path, contents: nil, attributes: nil) {
            throw AppError.message(L10n.format("Could not start output logging: %@", url.lastPathComponent))
        }
        self.fileHandle = try FileHandle(forWritingTo: url)
    }

    func append(_ slice: ArraySlice<UInt8>) {
        let chunk = Array(slice)
        queue.async { [weak self] in
            guard let self, !self.closed else { return }
            let clean = self.stripper.process(chunk[...])
            guard !clean.isEmpty else { return }
            do {
                try self.fileHandle.write(contentsOf: clean)
            } catch {
                self.closed = true
                try? self.fileHandle.close()
                DispatchQueue.main.async { [weak self] in
                    self?.onError?(error)
                }
            }
        }
    }

    func close() {
        queue.sync {
            guard !closed else { return }
            closed = true
            try? fileHandle.synchronize()
            try? fileHandle.close()
        }
    }
}

private final class SSHOutputView: LocalProcessTerminalView {
    var onDistribution: ((LinuxDistribution) -> Void)?
    var onRequestMenu: (() -> NSMenu?)?
    var onOutput: ((ArraySlice<UInt8>) -> Void)?
    private var detector: LinuxWelcomeDetector?
    private var welcomeDeadline: DispatchTime?

    func watchWelcome(_ enabled: Bool) {
        detector = enabled ? LinuxWelcomeDetector() : nil
        welcomeDeadline = nil
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        onOutput?(slice)
        super.dataReceived(slice: slice)
        guard detector != nil else { return }
        let now = DispatchTime.now()
        let deadline = welcomeDeadline ?? now + .seconds(10)
        welcomeDeadline = deadline
        guard now < deadline else { detector = nil; return }
        if let system = detector?.feed(slice) { onDistribution?(system) }
        if detector?.remaining == 0 { detector = nil }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        onRequestMenu?() ?? super.menu(for: event)
    }
}

final class ShellView: NSObject, SessionView, LocalProcessTerminalViewDelegate, NSMenuItemValidation {
    let view = NSView()
    private let terminal: SSHOutputView
    private let status = label(L10n.text("Connecting via SSH…"), size: 12, color: .secondaryLabelColor)
    private let logStatus = label("", size: 11, color: .systemRed)
    private lazy var closePaneButton: NSButton = {
        let view = button("", symbol: "xmark", target: self, action: #selector(closePane(_:)))
        view.isBordered = false
        view.controlSize = .small
        view.contentTintColor = .secondaryLabelColor
        view.toolTip = L10n.text("Close Split Pane")
        view.setAccessibilityLabel(L10n.text("Close Split Pane"))
        view.isHidden = true
        return view
    }()
    private var session: SSHSession?
    private var logger: TerminalOutputLogger?
    private var running = false
    private var connecting = false
    private var isLocal = false
    private var hasStarted = false
    private var reconnectKeyMonitor: Any?
    var suggestedFilename: String?
    var onReconnect: (() -> Void)?
    var onClosePane: (() -> Void)? {
        didSet { closePaneButton.isHidden = onClosePane == nil }
    }
    var onDistribution: ((LinuxDistribution) -> Void)? {
        get { terminal.onDistribution }
        set { terminal.onDistribution = newValue }
    }

    override init() {
        let options = TerminalOptions(scrollback: TerminalScrollback.selected.rawValue)
        terminal = SSHOutputView(frame: .zero, font: TerminalFontSize.font, options: options)
        super.init()
        terminal.processDelegate = self
        terminal.translatesAutoresizingMaskIntoConstraints = false
        terminal.bellStyle = TerminalBellPreference.enabled ? .sound : .none
        terminal.getTerminal().setCursorStyle(TerminalCursorPreference.selected)
        terminal.onRequestMenu = { [weak self] in self?.contextMenu() }
        terminal.onOutput = { [weak self] slice in self?.logger?.append(slice) }
        logStatus.isHidden = true
        logStatus.setContentHuggingPriority(.required, for: .horizontal)
        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        let footerStack = horizontal([status, NSView(), logStatus, closePaneButton], spacing: 8)
        pin(footerStack, in: footer, inset: 10)
        view.addSubview(terminal)
        view.addSubview(footer)
        NSLayoutConstraint.activate([
            terminal.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            terminal.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            terminal.topAnchor.constraint(equalTo: view.topAnchor),
            terminal.bottomAnchor.constraint(equalTo: footer.topAnchor),
            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    deinit {
        removeReconnectKeyMonitor()
    }

    private func installReconnectKeyMonitor() {
        guard reconnectKeyMonitor == nil else { return }
        reconnectKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  let window = self.view.window,
                  event.window === window,
                  window.attachedSheet == nil,
                  window.firstResponder === self.terminal else {
                return event
            }
            let isReturn = event.keyCode == 36 || event.keyCode == 76
            let unmodified = event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            if isReturn && unmodified && self.reconnectIfDisconnected() {
                return nil
            }
            return event
        }
    }

    private func removeReconnectKeyMonitor() {
        if let monitor = reconnectKeyMonitor {
            NSEvent.removeMonitor(monitor)
            reconnectKeyMonitor = nil
        }
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        let items: [(String, Selector, AnyObject)] = [
            (L10n.text("Copy"), #selector(copySelection(_:)), self),
            (L10n.text("Paste"), #selector(pasteClipboard(_:)), self)
        ]
        for (title, action, target) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = target
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let findItem = NSMenuItem(title: L10n.text("Find…"), action: #selector(showFindBar(_:)), keyEquivalent: "f")
        findItem.target = self
        menu.addItem(findItem)
        menu.addItem(.separator())
        for (title, action) in [
            (L10n.text("Print…"), #selector(printTerminal(_:))),
            (L10n.text("Save As…"), #selector(saveTerminalAs(_:)))
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        let logItem = NSMenuItem(
            title: logger == nil ? L10n.text("Log Output to File…") : L10n.text("Stop Logging Output"),
            action: #selector(toggleOutputLogging(_:)),
            keyEquivalent: ""
        )
        logItem.target = self
        menu.addItem(logItem)
        if onClosePane != nil {
            menu.addItem(.separator())
            let closeItem = NSMenuItem(title: L10n.text("Close Split Pane"), action: #selector(closePane(_:)), keyEquivalent: "")
            closeItem.target = self
            menu.addItem(closeItem)
        }
        return menu
    }

    @objc private func closePane(_ sender: Any?) {
        onClosePane?()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(copySelection(_:)):
            return hasSelection
        case #selector(pasteClipboard(_:)):
            return running && !(NSPasteboard.general.string(forType: .string)?.isEmpty ?? true)
        case #selector(showFindBar(_:)):
            return true
        case #selector(toggleOutputLogging(_:)):
            return logger != nil || running
        case #selector(printTerminal(_:)), #selector(saveTerminalAs(_:)):
            return !terminalBufferText().isEmpty
        default:
            return true
        }
    }

    @objc private func showFindBar(_ sender: Any?) {
        let item = NSMenuItem()
        item.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        terminal.performFindPanelAction(item)
    }

    @objc private func toggleOutputLogging(_ sender: Any?) {
        if logger != nil {
            stopOutputLogging()
            return
        }
        guard running else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText, .log]
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let baseName = (suggestedFilename ?? "terminal")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = "\(baseName.isEmpty ? "terminal" : baseName)-\(formatter.string(from: Date())).log"
        let handleResponse: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.startOutputLogging(to: url)
        }
        if let window = view.window {
            panel.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(panel.runModal())
        }
    }

    private func startOutputLogging(to url: URL) {
        stopOutputLogging()
        do {
            let newLogger = try TerminalOutputLogger(url: url)
            newLogger.onError = { [weak self] error in
                guard let self else { return }
                self.stopOutputLogging()
                showError(AppError.message(L10n.format("Output logging stopped: %@", error.localizedDescription)), in: self.view.window)
            }
            logger = newLogger
            logStatus.stringValue = "● " + L10n.format("Logging: %@", url.lastPathComponent)
            logStatus.toolTip = url.path
            logStatus.isHidden = false
        } catch {
            showError(AppError.message(L10n.format("Could not start output logging: %@", error.localizedDescription)), in: view.window)
        }
    }

    private func stopOutputLogging() {
        logger?.close()
        logger = nil
        logStatus.stringValue = ""
        logStatus.toolTip = nil
        logStatus.isHidden = true
    }

    private var hasSelection: Bool {
        terminal.selection.active && terminal.selection.hasSelectionRange && !terminal.selection.getSelectedText().isEmpty
    }

    private func terminalBufferText() -> String {
        let data = terminal.getTerminal().getBufferAsData(kind: .active, encoding: .utf8)
        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        while let last = lines.last, last.isEmpty {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    @objc private func copySelection(_ sender: Any?) {
        guard hasSelection else { return }
        terminal.copy(sender ?? self)
    }

    @objc private func pasteClipboard(_ sender: Any?) {
        guard running else { return }
        terminal.paste(sender ?? self)
    }

    @objc private func printTerminal(_ sender: Any?) {
        let text = terminalBufferText()
        guard !text.isEmpty else { return }
        let printInfo = NSPrintInfo.shared.copy() as! NSPrintInfo
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false
        let width = max(200, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        textView.isEditable = false
        textView.drawsBackground = true
        textView.backgroundColor = .white
        textView.textColor = .black
        textView.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        textView.sizeToFit()
        let operation = NSPrintOperation(view: textView, printInfo: printInfo)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        if let window = view.window {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }

    @objc private func saveTerminalAs(_ sender: Any?) {
        let text = terminalBufferText()
        guard !text.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let baseName = (suggestedFilename ?? "terminal")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = (baseName.isEmpty ? "terminal" : baseName) + ".txt"
        let handleResponse: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                showError(AppError.message(L10n.format("Could not save terminal output: %@", error.localizedDescription)), in: self?.view.window)
            }
        }
        if let window = view.window {
            panel.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(panel.runModal())
        }
    }

    private func reconnectIfDisconnected() -> Bool {
        guard hasStarted, !running, !connecting, let onReconnect else { return false }
        onReconnect()
        return true
    }

    func start(_ session: SSHSession) {
        removeReconnectKeyMonitor()
        self.session = session
        isLocal = false
        hasStarted = true
        connecting = true
        status.stringValue = L10n.text("Connecting via SSH…")
        status.toolTip = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try session.prepare() }
            DispatchQueue.main.async {
                guard let self, self.session === session else { return }
                self.connecting = false
                switch result {
                case .success(let launch):
                    self.running = true
                    self.terminal.watchWelcome(session.host.linuxDistribution == nil)
                    self.terminal.startProcess(executable: "/usr/bin/ssh",
                                               args: ["-tt"] + launch.arguments + ["--", session.host.address],
                                               environment: launch.environment.map { "\($0.key)=\($0.value)" })
                    self.status.stringValue = "SSH  ·  \(session.host.detail)"
                case .failure(let error):
                    let hint = self.onReconnect != nil ? "  ·  " + L10n.text("Press Enter to reconnect") : ""
                    self.status.stringValue = error.localizedDescription + hint
                    self.status.toolTip = error.localizedDescription
                    session.stop()
                    self.installReconnectKeyMonitor()
                }
            }
        }
    }

    func startLocal() {
        removeReconnectKeyMonitor()
        var environment = ProcessInfo.processInfo.environment
        let shell = getpwuid(getuid()).flatMap { $0.pointee.pw_shell }.map { String(cString: $0) } ?? "/bin/zsh"
        let executable = FileManager.default.isExecutableFile(atPath: shell) ? shell : "/bin/zsh"
        environment["TERM"] = "xterm-256color"
        environment["SHELL"] = executable
        isLocal = true
        hasStarted = true
        connecting = false
        running = true
        terminal.startProcess(executable: executable, args: ["-l"],
                              environment: environment.map { "\($0.key)=\($0.value)" },
                              currentDirectory: FileManager.default.homeDirectoryForCurrentUser.path)
        status.stringValue = L10n.format("Local Terminal  ·  %@", (executable as NSString).lastPathComponent)
    }

    func stop() {
        removeReconnectKeyMonitor()
        stopOutputLogging()
        terminal.watchWelcome(false)
        session?.stop()
        session = nil
        connecting = false
        if running { terminal.terminate() }
        running = false
    }

    func focus() { view.window?.makeFirstResponder(terminal) }

    func updateAppearance() {
        let dark = view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let colors = TerminalTheme.selected.colors(dark: dark)
        terminal.nativeBackgroundColor = colors.background
        terminal.nativeForegroundColor = colors.foreground
    }

    func updateFont() {
        let font = TerminalFontSize.font
        if terminal.font != font {
            terminal.font = font
        }
        terminal.bellStyle = TerminalBellPreference.enabled ? .sound : .none
        terminal.getTerminal().setCursorStyle(TerminalCursorPreference.selected)
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.running else { return }
            self.running = false
            self.connecting = false
            self.stopOutputLogging()
            self.session?.stop()
            let base = exitCode.map { L10n.format("Session ended  ·  Exit status %d", $0) } ?? L10n.text("Session disconnected")
            let hint = self.onReconnect != nil
                ? "  ·  " + L10n.text(self.isLocal ? "Press Enter to restart" : "Press Enter to reconnect")
                : ""
            self.status.stringValue = base + hint
            self.installReconnectKeyMonitor()
        }
    }
}

private final class TransferCancellation {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { throw CancellationError() }
    }
}

final class FileBrowser: NSObject, SessionView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSMenuItemValidation {
    let view = NSView()
    private let table = NSTableView()
    private let localTable = NSTableView()
    private let localPath = NSTextField(string: "")
    private let leftPicker = NSPopUpButton(frame: .zero, pullsDown: true)
    private var leftSession: SSHSession?
    private var leftClient: SFTPClient?
    private var leftDirectory = "."
    private var leftListing: [RemoteEntry] = []
    private var leftEntries: [RemoteEntry] = []
    private var leftReady = false
    private var launches = [URL]()
    var onConnectLeft: ((Host) -> Void)?
    var onEnterLeftAddress: (() -> Void)?
    private let localFilter = NSSearchField()
    private let remoteFilter = NSSearchField()
    private enum DraggedFile {
        case local(URL, directory: Bool)
        case remote(path: String, name: String, directory: Bool, left: Bool)
    }
    private let dragType = NSPasteboard.PasteboardType("com.iterminal.native.sftp-file")
    private var dragFile: (id: String, file: DraggedFile)?
    private var localListing: [(url: URL, entry: RemoteEntry)] = []
    private var remoteListing: [RemoteEntry] = []
    private let remoteTitle = label(L10n.text("Remote"), size: 14, weight: .semibold)
    private let remoteIcon = NSImageView()
    private var leftDistribution: LinuxDistribution?
    private var remoteDistribution: LinuxDistribution?
    private let remotePlaceholder = NSView()
    private let hostPicker = NSPopUpButton(frame: .zero, pullsDown: true)
    private var remoteControls: [NSView] = []
    private var remotePromptTop: NSLayoutConstraint?
    private var choices: [Host] = []
    var onConnect: ((Host) -> Void)?
    var onEnterAddress: (() -> Void)?
    var onDistribution: ((Host, LinuxDistribution) -> Void)?
    private var localEntries: [(url: URL, entry: RemoteEntry)] = []
    private var localDirectory = FileManager.default.homeDirectoryForCurrentUser
    private var localRequest = UUID()
    private let path = NSTextField()
    private let status = label(L10n.text("Disconnected"), size: 12, color: .secondaryLabelColor)
    private let progress = NSProgressIndicator()
    private let worker = DispatchQueue(label: "com.iterminal.native.sftp", qos: .userInitiated)
    private var client: SFTPClient?
    private var session: SSHSession?
    private var entries = [RemoteEntry]()
    private var directory = "."
    private var busy = false
    private var connected = false
    private var cancellation: TransferCancellation?
    private lazy var up = button("", symbol: "arrow.up", target: self, action: #selector(goUp))
    private lazy var refresh = button("", symbol: "arrow.clockwise", target: self, action: #selector(reload))
    private lazy var upload = button("", symbol: "arrow.up.doc", target: self, action: #selector(uploadFile))
    private lazy var download = button("", symbol: "arrow.down.doc", target: self, action: #selector(downloadFile))
    private lazy var sendSelected = button("", symbol: "arrow.right", target: self, action: #selector(uploadSelection))
    private lazy var receiveSelected = button("", symbol: "arrow.left", target: self, action: #selector(downloadSelection))
    private lazy var cancel = button(L10n.text("Cancel Transfer"), target: self, action: #selector(cancelTransfer))

    override init() {
        super.init()
        for (control, name) in [(sendSelected, L10n.text("Send to remote")), (receiveSelected, L10n.text("Save locally")),
                                (upload, L10n.text("Choose a local file to upload")), (download, L10n.text("Choose download location"))] {
            control.toolTip = name
            control.setAccessibilityLabel(name)
        }
        up.toolTip = L10n.text("Parent directory")
        refresh.toolTip = L10n.text("Refresh")
        path.placeholderString = L10n.text("Remote directory")
        path.isEditable = true
        path.isBezeled = true
        path.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        path.target = self
        path.action = #selector(navigate)
        path.setContentHuggingPriority(.defaultLow, for: .horizontal)
        localPath.controlSize = .small
        localPath.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        localPath.target = self
        localPath.action = #selector(navigateLocal)
        let localUp = button("", symbol: "arrow.up", target: self, action: #selector(goUpLocal))
        localUp.setAccessibilityLabel(L10n.text("Open local parent directory"))
        let localRefresh = button("", symbol: "arrow.clockwise", target: self, action: #selector(refreshLocal))
        localRefresh.setAccessibilityLabel(L10n.text("Refresh local directory"))
        for filter in [localFilter, remoteFilter] {
            filter.placeholderString = L10n.text("Filter files")
            filter.controlSize = .small
            filter.delegate = self
        }
        let localTools = horizontal([leftPicker, localFilter, sendSelected, upload, actions(left: true)])
        let local = filePane(localTable, toolbar: localTools,
                             address: horizontal([localUp, localRefresh, localPath]),
                             onOpen: #selector(openLocalSelection))
        let switchHost = button("", symbol: "arrow.left.arrow.right", target: self, action: #selector(showHostPicker))
        switchHost.setAccessibilityLabel(L10n.text("Choose remote host"))
        remoteIcon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        remoteIcon.heightAnchor.constraint(equalTo: remoteIcon.widthAnchor).isActive = true
        remoteIcon.isHidden = true
        let remoteTools = horizontal([remoteIcon, remoteTitle, remoteFilter, receiveSelected, download, actions(left: false)])
        let remoteAddress = horizontal([up, refresh, path, switchHost])
        remoteControls = [remoteTools, remoteAddress]
        let remote = filePane(table, toolbar: remoteTools, address: remoteAddress,
                              onOpen: #selector(openSelection))
        remotePlaceholder.wantsLayer = true
        remotePlaceholder.translatesAutoresizingMaskIntoConstraints = false
        remote.addSubview(remotePlaceholder)
        let prompt = vertical([label(L10n.text("Connect to a remote host"), size: 16, weight: .semibold),
                               label(L10n.text("Choose a host to transfer files between panes."), size: 12, color: .secondaryLabelColor),
                               hostPicker], spacing: 10)
        prompt.alignment = .centerX
        prompt.translatesAutoresizingMaskIntoConstraints = false
        remotePlaceholder.addSubview(prompt)
        let promptTop = remotePlaceholder.topAnchor.constraint(equalTo: remote.topAnchor)
        remotePromptTop = promptTop
        NSLayoutConstraint.activate([
            remotePlaceholder.leadingAnchor.constraint(equalTo: remote.leadingAnchor),
            remotePlaceholder.trailingAnchor.constraint(equalTo: remote.trailingAnchor),
            promptTop,
            remotePlaceholder.bottomAnchor.constraint(equalTo: remote.bottomAnchor),
            prompt.centerXAnchor.constraint(equalTo: remotePlaceholder.centerXAnchor),
            prompt.centerYAnchor.constraint(equalTo: remotePlaceholder.centerYAnchor)
        ])
        let panes = FilePaneSplitView()
        panes.isVertical = true
        panes.dividerStyle = .thin
        panes.addArrangedSubview(local)
        panes.addArrangedSubview(remote)
        progress.style = .bar
        progress.isIndeterminate = false
        progress.isHidden = true
        progress.minValue = 0
        progress.maxValue = 1
        progress.widthAnchor.constraint(equalToConstant: 95).isActive = true
        let footer = horizontal([status, NSView(), progress, cancel])
        let content = vertical([panes, footer], spacing: 0)
        NSLayoutConstraint.activate([
            panes.widthAnchor.constraint(equalTo: content.widthAnchor),
            footer.widthAnchor.constraint(equalTo: content.widthAnchor)
        ])
        pin(content, in: view, inset: 8)
        updateControls()
        loadLocal(localDirectory)
    }

    func updateHosts(_ hosts: [Host]) {
        choices = hosts.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        updateRemoteIcon(displayDistribution(for: session, detected: remoteDistribution))
        hostPicker.removeAllItems()
        hostPicker.addItem(withTitle: L10n.text("Choose Host"))
        for (index, host) in choices.enumerated() {
            let item = NSMenuItem(title: host.title, action: #selector(selectHost(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.toolTip = host.detail
            item.image = host.displayDistribution?.icon
            hostPicker.menu?.addItem(item)
        }
        if !choices.isEmpty { hostPicker.menu?.addItem(.separator()) }
        leftPicker.removeAllItems()
        leftPicker.addItem(withTitle: leftSession?.host.title ?? L10n.text("Local"))
        leftPicker.item(at: 0)?.image = displayDistribution(for: leftSession, detected: leftDistribution)?.icon
        let localItem = NSMenuItem(title: L10n.text("Local"), action: #selector(useLocal), keyEquivalent: "")
        localItem.target = self
        leftPicker.menu?.addItem(localItem)
        for (index, host) in choices.enumerated() {
            let item = NSMenuItem(title: host.title, action: #selector(selectLeftHost(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.image = host.displayDistribution?.icon
            leftPicker.menu?.addItem(item)
        }
        let leftManual = NSMenuItem(title: L10n.text("Enter Address…"), action: #selector(enterLeftAddress), keyEquivalent: "")
        leftManual.target = self
        leftPicker.menu?.addItem(leftManual)

        let manual = NSMenuItem(title: L10n.text("Enter Address…"), action: #selector(enterAddress), keyEquivalent: "")
        manual.target = self
        hostPicker.menu?.addItem(manual)
    }

    private func displayDistribution(for session: SSHSession?, detected: LinuxDistribution?) -> LinuxDistribution? {
        guard let host = session?.host else { return nil }
        let saved = choices.first { $0.id == host.id && $0.distributionEndpoint == host.distributionEndpoint } ?? host
        return saved.linuxDistribution ?? detected ?? saved.displayDistribution
    }

    @objc private func selectHost(_ sender: NSMenuItem) {
        guard choices.indices.contains(sender.tag) else { return }
        onConnect?(choices[sender.tag])
    }

    @objc private func enterAddress() { onEnterAddress?() }
    @objc private func enterLeftAddress() { onEnterLeftAddress?() }

    @objc private func selectLeftHost(_ item: NSMenuItem) {
        guard !busy, choices.indices.contains(item.tag) else { return }
        onConnectLeft?(choices[item.tag])
    }

    @objc private func useLocal() {
        guard !busy else { return }
        leftSession?.stop()
        leftSession = nil
        leftDistribution = nil
        leftReady = false
        worker.async { [weak self] in self?.leftClient = nil }
        applyFilters()
        status.stringValue = connected ? L10n.format("Items: %lld", entries.count) : L10n.text("Disconnected")
        status.toolTip = nil
        loadLocal(localDirectory)
        updateHosts(choices)
    }

    func startLeft(_ session: SSHSession) {
        guard !busy else { return }
        leftSession?.stop()
        leftSession = session
        leftDistribution = nil
        leftReady = false
        leftListing = []
        localRequest = UUID()
        localPath.stringValue = ""
        updateHosts(choices)
        applyFilters()
        busy = true
        updateControls()
        status.stringValue = L10n.text("Connecting to the host on the left…")
        worker.async { [weak self] in
            let result = Result { () -> (String, [RemoteEntry]) in
                let client = try startSFTP(session: session)
                let listing = try client.directory(".")
                self?.leftClient = client
                return listing
            }
            DispatchQueue.main.async {
                guard let self, self.leftSession === session else { return }
                self.busy = false
                switch result {
                case .success(let listing):
                    self.leftReady = true
                    self.applyLeft(listing)
                case .failure(let error):
                    session.stop()
                    self.useLocal()
                    showError(error, in: self.view.window)
                }
                self.updateControls()
            }
            if case .success = result, let client = self?.leftClient {
                self?.identifyDistribution(using: client, session: session, left: true)
            }
        }
    }

    private func applyLeft(_ listing: (String, [RemoteEntry])) {
        (leftDirectory, leftListing) = listing
        localPath.stringValue = leftDirectory
        applyFilters()
        status.stringValue = L10n.format("Left · Items: %lld", leftEntries.count)
        status.toolTip = nil
    }

    @objc private func showHostPicker() {
        guard connected, !busy else { return }
        remotePlaceholder.isHidden.toggle()
        table.enclosingScrollView?.alphaValue = remotePlaceholder.isHidden ? 1 : 0
    }

    private func joinPath(_ folder: String, _ name: String) -> String {
        folder.hasSuffix("/") ? folder + name : folder + "/" + name
    }

    private func listLeft(_ target: String) {
        perform(L10n.text("Reading the left directory…"), left: true, operation: { client, _ in try client.directory(target) },
                completion: { [weak self] in self?.applyLeft($0) })
    }

    private func copyBetweenHosts(path: String, name: String, directory: Bool, fromLeft: Bool, into target: String) {
        let destination = joinPath(target, name)
        let leftCurrent = leftDirectory
        let rightCurrent = self.directory
        perform(L10n.text("Copying to the other host…"), transfer: true, operation: { [weak self] right, progress in
            guard let left = self?.leftClient else { throw AppError.message(L10n.text("The remote host on the left has disconnected.")) }
            let source = fromLeft ? left : right
            let peer = fromLeft ? right : left
            try source.copy(path, directory: directory, to: destination, on: peer, progress: progress)
            return try peer.directory(fromLeft ? rightCurrent : leftCurrent)
        }, completion: { [weak self] listing in
            if fromLeft { self?.apply(listing) } else { self?.applyLeft(listing) }
        })
    }

    private func paneEntry(left: Bool, contextual: Bool = false) -> RemoteEntry? {
        let grid = left ? localTable : table
        let row = contextual && grid.clickedRow >= 0 ? grid.clickedRow : grid.selectedRow
        if !left { return entries.indices.contains(row) ? entries[row] : nil }
        if leftSession != nil { return leftEntries.indices.contains(row) ? leftEntries[row] : nil }
        return localEntries.indices.contains(row) ? localEntries[row].entry : nil
    }

    private func actions(left: Bool) -> NSPopUpButton {
        let picker = NSPopUpButton(frame: .zero, pullsDown: true)
        picker.menu = operationMenu(left: left, contextual: false)
        return picker
    }

    private func operationMenu(left: Bool, contextual: Bool) -> NSMenu {
        let menu = NSMenu()
        if !contextual { menu.addItem(withTitle: L10n.text("Actions"), action: nil, keyEquivalent: "") }
        for (title, action) in [(L10n.text("Open"), #selector(openFromMenu(_:))), (L10n.text("Open With…"), #selector(openWithFromMenu(_:))),
                                (L10n.text("Rename…"), #selector(renameFromMenu(_:))), (L10n.text("Delete…"), #selector(deleteFromMenu(_:))),
                                (L10n.text("New Folder…"), #selector(createFolderFromMenu(_:)))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.tag = (left ? 1 : 0) + (contextual ? 2 : 0)
            menu.addItem(item)
        }
        return menu
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard !busy else { return false }
        switch item.action {
        case #selector(selectHost(_:)), #selector(selectLeftHost(_:)):
            return choices.indices.contains(item.tag)
        case #selector(enterAddress), #selector(enterLeftAddress), #selector(useLocal):
            return true
        default:
            break
        }
        let left = item.tag & 1 != 0
        guard left ? (leftSession == nil || leftReady) : connected else { return false }
        if item.action == #selector(createFolderFromMenu(_:)) { return true }
        guard let entry = paneEntry(left: left, contextual: item.tag & 2 != 0) else { return false }
        return item.action != #selector(openWithFromMenu(_:)) || !entry.isDirectory
    }

    @objc private func openFromMenu(_ item: NSMenuItem) {
        openItem(left: item.tag & 1 != 0, application: nil, contextual: item.tag & 2 != 0)
    }

    @objc private func openWithFromMenu(_ item: NSMenuItem) {
        let left = item.tag & 1 != 0
        guard let selected = paneEntry(left: left, contextual: item.tag & 2 != 0), let window = view.window else { return }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = false
        picker.allowedContentTypes = [.applicationBundle]
        picker.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        picker.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let application = picker.url else { return }
            self?.openItem(left: left, application: application, entry: selected)
        }
    }

    private func openItem(left: Bool, application: URL?, contextual: Bool = false, entry: RemoteEntry? = nil) {
        guard let entry = entry ?? paneEntry(left: left, contextual: contextual) else { return }
        if entry.isDirectory {
            if left { if leftSession != nil { listLeft(joinPath(leftDirectory, entry.name)) }
                      else { loadLocal(localDirectory.appendingPathComponent(entry.name)) } }
            else { list(fullPath(entry.name)) }
            return
        }
        if left && leftSession == nil {
            launchFile(localDirectory.appendingPathComponent(entry.name), with: application)
            return
        }
        let source = joinPath(left ? leftDirectory : directory, entry.name)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("iTerminal-open-\(UUID())")
        let destination = scratch.appendingPathComponent(entry.name)
        perform(L10n.text("Preparing to open file…"), transfer: true, left: left, operation: { client, progress in
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false,
                                                   attributes: [.posixPermissions: 0o700])
            do { try client.download(source, to: destination, replace: false, progress: progress) }
            catch { try? FileManager.default.removeItem(at: scratch); throw error }
        }, completion: { [weak self] in
            self?.launches.append(scratch)
            self?.launchFile(destination, with: application)
        })
    }

    private func launchFile(_ file: URL, with application: URL?) {
        if let application {
            NSWorkspace.shared.open([file], withApplicationAt: application, configuration: .init()) { [weak self] _, error in
                if let error { DispatchQueue.main.async { showError(error, in: self?.view.window) } }
            }
        } else {
            NSWorkspace.shared.open(file)
        }
    }

    @objc private func createFolderFromMenu(_ item: NSMenuItem) {
        let left = item.tag & 1 != 0
        askName(L10n.text("New Folder"), initial: "") { [weak self] name in
            self?.mutatePane(left: left, local: { folder in
                try FileManager.default.createDirectory(at: folder.appendingPathComponent(name), withIntermediateDirectories: false)
            }, remote: { client, path in try client.makeDirectory(path + "/" + name) })
        }
    }

    @objc private func renameFromMenu(_ item: NSMenuItem) {
        let left = item.tag & 1 != 0
        guard let entry = paneEntry(left: left, contextual: item.tag & 2 != 0) else { return }
        askName(L10n.text("Rename"), initial: entry.name) { [weak self] name in
            guard name != entry.name else { return }
            self?.mutatePane(left: left, local: { folder in
                try FileManager.default.moveItem(at: folder.appendingPathComponent(entry.name), to: folder.appendingPathComponent(name))
            }, remote: { client, path in try client.rename(path + "/" + entry.name, to: path + "/" + name) })
        }
    }

    @objc private func deleteFromMenu(_ item: NSMenuItem) {
        let left = item.tag & 1 != 0
        guard let window = view.window, let entry = paneEntry(left: left, contextual: item.tag & 2 != 0) else { return }
        let alert = NSAlert()
        alert.messageText = L10n.format("Delete “%@”?", entry.name)
        alert.informativeText = left && leftSession == nil ? L10n.text("The local item will move to the Trash.") : L10n.text("Remote deletion cannot be undone. The directory must be empty.")
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.addButton(withTitle: L10n.text("Delete")).hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertSecondButtonReturn else { return }
            self?.mutatePane(left: left, local: { folder in
                try FileManager.default.trashItem(at: folder.appendingPathComponent(entry.name), resultingItemURL: nil)
            }, remote: { client, path in try client.remove(path + "/" + entry.name, directory: entry.isDirectory) })
        }
    }

    private func askName(_ title: String, initial: String, apply: @escaping (String) -> Void) {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = title
        let field = NSTextField(string: initial)
        field.frame = NSRect(x: 0, y: 0, width: 300, height: 26)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: L10n.text("OK"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let name = field.stringValue
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name != ".", name != "..",
                  !name.contains("/"), !name.contains("\0") else {
                showError(AppError.message(L10n.text("Enter a valid filename.")), in: window)
                return
            }
            apply(name)
        }
    }

    private func mutatePane(left: Bool, local: (URL) throws -> Void,
                            remote: @escaping (SFTPClient, String) throws -> Void) {
        if left && leftSession == nil {
            do { try local(localDirectory); refreshLocal() }
            catch { showError(error, in: view.window) }
            return
        }
        let base = left ? leftDirectory : directory
        let prefix = base == "/" ? "" : base
        perform(L10n.text("Updating files…"), left: left, operation: { client, _ in
            try remote(client, prefix)
            return try client.directory(base)
        }, completion: { [weak self] listing in
            if left { self?.applyLeft(listing) } else { self?.apply(listing) }
        })
    }

    private func filePane(_ table: NSTableView, toolbar: NSStackView, address: NSStackView, onOpen: Selector) -> NSView {
        for (id, name, width) in [("name", L10n.text("Name"), 220), ("size", L10n.text("Size"), 78)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.title = name
            column.width = CGFloat(width)
            column.minWidth = id == "name" ? 92 : 55
            if id == "name" { column.resizingMask = .autoresizingMask }
            table.addTableColumn(column)
        }
        table.headerView = FileColumnHeader()
        table.backgroundColor = .clear
        table.target = self
        table.doubleAction = onOpen
        table.dataSource = self
        table.delegate = self
        table.menu = operationMenu(left: table === localTable, contextual: true)
        table.registerForDraggedTypes([dragType])
        table.setDraggingSourceOperationMask(.copy, forLocal: true)
        table.rowHeight = 28
        table.style = .inset
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.scrollerStyle = .overlay
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let pane = NSView()
        let stack = vertical([toolbar, address, scroll], spacing: 8)
        toolbar.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        address.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        scroll.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        pin(stack, in: pane, inset: 10)
        return pane
    }

    func start(_ session: SSHSession) {
        stopRemote()
        self.session = session
        remoteDistribution = nil
        remoteTitle.stringValue = session.host.title
        updateRemoteIcon(displayDistribution(for: session, detected: nil))
        remoteListing = []
        remoteFilter.stringValue = ""
        applyFilters()
        path.stringValue = ""
        status.stringValue = L10n.text("Connecting via SFTP…")
        busy = true
        updateControls()
        worker.async { [weak self] in
            guard let self else { return }
            let result = Result {
                let client = try startSFTP(session: session)
                let listing = try client.directory(".")
                self.client = client
                return listing
            }
            DispatchQueue.main.async {
                guard self.session === session else { return }
                self.busy = false
                switch result {
                case .success(let listing):
                    self.connected = true
                    self.apply(listing)
                case .failure(let error):
                    session.stop()
                    self.status.stringValue = error.localizedDescription
                    self.status.toolTip = error.localizedDescription
                }
                self.updateControls()
            }
            if case .success = result, let client = self.client {
                self.identifyDistribution(using: client, session: session, left: false)
            }
        }
    }

    private func identifyDistribution(using client: SFTPClient, session: SSHSession, left: Bool) {
        guard session.host.linuxDistribution == nil, let system = client.linuxDistribution() else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, (left ? self.leftSession : self.session) === session else { return }
            if left {
                self.leftDistribution = system
                self.leftPicker.item(at: 0)?.image = self.displayDistribution(for: session, detected: system)?.icon
            } else {
                self.remoteDistribution = system
                self.updateRemoteIcon(self.displayDistribution(for: session, detected: system))
            }
            self.onDistribution?(session.host, system)
        }
    }

    private func updateRemoteIcon(_ system: LinuxDistribution?) {
        remoteIcon.image = system?.icon
        remoteIcon.isHidden = system == nil
    }

    func stop() {
        localRequest = UUID()
        leftSession?.stop()
        leftSession = nil
        worker.async { [weak self] in self?.leftClient = nil }
        for file in launches { try? FileManager.default.removeItem(at: file) }
        stopRemote()
    }

    private func stopRemote() {
        cancellation?.cancel()
        cancellation = nil
        connected = false
        session?.stop()
        session = nil
        worker.async { [self] in client = nil }
    }

    func focus() { view.window?.makeFirstResponder(table) }
    func updateAppearance() {}
    func updateFont() {}

    private func apply(_ listing: (String, [RemoteEntry])) {
        (directory, remoteListing) = listing
        path.stringValue = directory
        applyFilters()
        status.stringValue = L10n.format("Items: %lld", entries.count)
        status.toolTip = nil
    }

    private func updateControls() {
        let ready = connected && !busy
        remotePlaceholder.isHidden = connected || busy
        table.enclosingScrollView?.alphaValue = remotePlaceholder.isHidden ? 1 : 0
        for control in remoteControls { control.isHidden = !connected && !busy }
        remotePromptTop?.constant = connected ? 70 : 0
        hostPicker.isEnabled = !busy
        remoteFilter.isEnabled = ready
        up.isEnabled = ready && directory != "/"
        refresh.isEnabled = ready
        path.isEnabled = ready
        upload.isEnabled = ready
        download.isEnabled = ready && selected.map { !$0.isDirectory } == true
        receiveSelected.isEnabled = download.isEnabled
        sendSelected.isEnabled = ready && (leftSession != nil ? leftReady && paneEntry(left: true) != nil :
            localEntries.indices.contains(localTable.selectedRow) && !localEntries[localTable.selectedRow].entry.isDirectory)
        if leftSession != nil {
            receiveSelected.isEnabled = ready && leftReady && selected != nil
        }
        leftPicker.isEnabled = !busy
        cancel.isHidden = cancellation == nil
        progress.isHidden = cancellation == nil
        cancel.isEnabled = cancellation != nil
    }

    private var selected: RemoteEntry? {
        entries.indices.contains(table.selectedRow) ? entries[table.selectedRow] : nil
    }

    private func fullPath(_ name: String) -> String {
        directory.hasSuffix("/") ? directory + name : directory + "/" + name
    }

    private func perform<T>(_ title: String, transfer: Bool = false,
                            left: Bool = false,
                            operation: @escaping (SFTPClient, @escaping (UInt64, UInt64?) throws -> Void) throws -> T,
                            completion: @escaping (T) -> Void) {
        guard !busy, let currentSession = left ? leftSession : session, left ? leftReady : connected else { return }
        busy = true
        status.stringValue = title
        let cancellation = TransferCancellation()
        if transfer {
            self.cancellation = cancellation
            progress.doubleValue = 0
        }
        updateControls()
        worker.async { [weak self] in
            guard let self else { return }
            var lastUpdate = Date.distantPast
            let result = Result {
                guard let client = left ? self.leftClient : self.client else { throw AppError.message(L10n.text("The SFTP session has closed.")) }
                return try operation(client) { [weak self] amount, total in
                    try cancellation.check()
                    let now = Date()
                    guard now.timeIntervalSince(lastUpdate) >= 0.15 else { return }
                    lastUpdate = now
                    DispatchQueue.main.async {
                        guard let self, self.cancellation === cancellation else { return }
                        self.progress.doubleValue = total.map { $0 == 0 ? 1 : min(1, Double(amount) / Double($0)) } ?? 0
                        self.status.stringValue = "\(title)  ·  \(ByteCountFormatter.string(fromByteCount: Int64(clamping: amount), countStyle: .file))"
                    }
                }
            }
            DispatchQueue.main.async {
                guard (left ? self.leftSession : self.session) === currentSession else { return }
                self.busy = false
                self.cancellation = nil
                self.status.stringValue = L10n.format("Items: %lld", self.entries.count)
                switch result {
                case .success(let result): completion(result)
                case .failure(is CancellationError): self.status.stringValue = L10n.text("Transfer canceled")
                case .failure(let error):
                    self.path.stringValue = self.directory
                    showError(error, in: self.view.window)
                }
                self.updateControls()
            }
        }
    }

    private func list(_ target: String) {
        perform(L10n.text("Reading directory…"), operation: { client, _ in try client.directory(target) },
                completion: { [weak self] in self?.apply($0) })
    }

    @objc private func goUp() { list(fullPath("..")) }
    @objc private func reload() { list(directory) }
    @objc private func navigate() {
        let target = path.stringValue
        list(target.hasPrefix("/") ? target : fullPath(target))
    }
    @objc private func cancelTransfer() {
        cancellation?.cancel()
        cancel.isEnabled = false
        status.stringValue = L10n.text("Canceling transfer…")
    }

    @objc private func openSelection() {
        guard let selected else { return }
        if selected.isDirectory {
            list(fullPath(selected.name))
        } else if selected.isSymlink || selected.kind == nil {
            let remote = fullPath(selected.name)
            perform(L10n.text("Reading item…"), operation: { client, _ in try client.isDirectory(remote) }) { [weak self] directory in
                if directory { self?.list(remote) } else { self?.openItem(left: false, application: nil) }
            }
        } else {
            openItem(left: false, application: nil)
        }
    }

    @objc private func downloadFile() {
        guard !busy, let selected, !selected.isDirectory, let window = view.window else { return }
        let remote = fullPath(selected.name)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = selected.name
        panel.directoryURL = localDirectory
        panel.beginSheetModal(for: window) { [weak self] answer in
            guard let self, answer == .OK, let destination = panel.url else { return }
            let replace = FileManager.default.fileExists(atPath: destination.path)
            self.perform(L10n.text("Downloading…"), transfer: true, operation: { client, progress in
                try client.download(remote, to: destination, replace: replace, progress: progress)
            }, completion: { [weak self] in self?.status.stringValue = L10n.format("Downloaded %@", selected.name) })
        }
    }

    @objc private func uploadFile() {
        guard !busy, let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.directoryURL = localDirectory
        panel.beginSheetModal(for: window) { [weak self] answer in
            if answer == .OK, let source = panel.url { self?.upload(source) }
        }
    }

    @objc private func uploadSelection() {
        if leftSession != nil {
            guard let entry = paneEntry(left: true) else { return }
            copyBetweenHosts(path: joinPath(leftDirectory, entry.name), name: entry.name, directory: entry.isDirectory,
                             fromLeft: true, into: directory)
            return
        }
        guard localEntries.indices.contains(localTable.selectedRow) else { return }
        let file = localEntries[localTable.selectedRow]
        if !file.entry.isDirectory { upload(file.url) }
    }

    private func upload(_ source: URL, to destination: String? = nil) {
        guard let window = view.window else { return }
        let remote = destination ?? fullPath(source.lastPathComponent)
        perform(L10n.text("Checking destination…"), operation: { client, _ in try client.exists(remote) }) { [weak self] exists in
            guard let self else { return }
            if exists {
                self.confirmReplacement(remote, in: window) { self.sendFile(source, to: remote, replace: true) }
            } else {
                self.sendFile(source, to: remote, replace: false)
            }
        }
    }

    @objc private func downloadSelection() {
        guard let selected else { return }
        if leftReady {
            copyBetweenHosts(path: fullPath(selected.name), name: selected.name, directory: selected.isDirectory,
                             fromLeft: false, into: leftDirectory)
            return
        }
        guard !selected.isDirectory else { return }
        receiveFile(fullPath(selected.name), to: localDirectory.appendingPathComponent(selected.name))
    }

    private func receiveFile(_ remote: String, to destination: URL) {
        guard let window = view.window else { return }
        let replace = FileManager.default.fileExists(atPath: destination.path)
        let transfer = { [weak self] in
            self?.perform(L10n.text("Downloading…"), transfer: true, operation: { client, progress in
                try client.download(remote, to: destination, replace: replace, progress: progress)
            }, completion: { [weak self] in self?.refreshLocal() })
        }
        if replace {
            confirmReplacement(destination.path, in: window) { transfer() }
        } else {
            transfer()
        }
    }

    private func confirmReplacement(_ path: String, in window: NSWindow, action: @escaping () -> Void) {
        let confirmation = NSAlert()
        confirmation.messageText = L10n.text("Replace file?")
        confirmation.informativeText = path
        confirmation.addButton(withTitle: L10n.text("Cancel"))
        confirmation.addButton(withTitle: L10n.text("Replace")).keyEquivalent = ""
        confirmation.beginSheetModal(for: window) { result in
            if result == .alertSecondButtonReturn { action() }
        }
    }

    @objc private func openLocalSelection() {
        if leftSession != nil {
            openItem(left: true, application: nil)
            return
        }
        guard localEntries.indices.contains(localTable.selectedRow) else { return }
        let item = localEntries[localTable.selectedRow]
        if item.entry.isDirectory { loadLocal(item.url) }
    }

    @objc private func refreshLocal() { if leftSession != nil { listLeft(leftDirectory) } else { loadLocal(localDirectory) } }

    @objc private func goUpLocal() { if leftSession != nil { listLeft(joinPath(leftDirectory, "..")) } else { loadLocal(localDirectory.deletingLastPathComponent()) } }

    @objc private func navigateLocal() {
        if leftSession != nil {
            let input = localPath.stringValue
            listLeft(input.hasPrefix("/") ? input : joinPath(leftDirectory, input))
            return
        }
        let input = (localPath.stringValue as NSString).expandingTildeInPath
        guard !input.isEmpty else { localPath.stringValue = localDirectory.path; return }
        let target = input.hasPrefix("/") ? URL(fileURLWithPath: input) : localDirectory.appendingPathComponent(input)
        loadLocal(target)
    }

    private func loadLocal(_ url: URL) {
        let request = UUID()
        localRequest = request
        let folder = url.standardizedFileURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result {
                let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
                let files = try FileManager.default.contentsOfDirectory(at: folder,
                    includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
                return files.map { file in
                    let values = try? file.resourceValues(forKeys: keys)
                    let entry = RemoteEntry(name: file.lastPathComponent, size: values?.fileSize.flatMap(UInt64.init(exactly:)),
                                            kind: values?.isDirectory == true ? 0o040000 : nil)
                    return (url: file, entry: entry)
                }.sorted {
                    if $0.entry.isDirectory != $1.entry.isDirectory { return $0.entry.isDirectory }
                    return $0.entry.name.localizedStandardCompare($1.entry.name) == .orderedAscending
                }
            }
            DispatchQueue.main.async {
                guard let self, self.localRequest == request else { return }
                switch result {
                case .success(let files):
                    self.localDirectory = folder
                    self.localListing = files
                    self.applyFilters()
                case .failure(let error):
                    showError(error, in: self.view.window)
                }
                self.localPath.stringValue = self.localDirectory.path
                self.updateControls()
            }
        }
    }

    func controlTextDidChange(_ notification: Notification) { applyFilters() }

    private func applyFilters() {
        let localTerm = localFilter.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let remoteTerm = remoteFilter.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        leftEntries = leftListing.filter { localTerm.isEmpty || $0.name.localizedCaseInsensitiveContains(localTerm) }
        localEntries = localListing.filter { localTerm.isEmpty || $0.entry.name.localizedCaseInsensitiveContains(localTerm) }
        entries = remoteListing.filter { remoteTerm.isEmpty || $0.name.localizedCaseInsensitiveContains(remoteTerm) }
        localTable.deselectAll(nil)
        table.deselectAll(nil)
        localTable.reloadData()
        table.reloadData()
        updateControls()
    }

    private func sendFile(_ source: URL, to remote: String, replace: Bool) {
        let directory = self.directory
        perform(L10n.text("Uploading…"), transfer: true, operation: { client, progress in
            try client.upload(source, to: remote, replace: replace, progress: progress)
            return try client.directory(directory)
        }, completion: { [weak self] result in self?.apply(result) })
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        guard connected, !busy else { return nil }
        let file: DraggedFile
        if tableView === localTable, leftSession != nil {
            guard leftReady, leftEntries.indices.contains(row) else { return nil }
            let item = leftEntries[row]
            file = .remote(path: joinPath(leftDirectory, item.name), name: item.name, directory: item.isDirectory, left: true)
        } else if tableView === localTable {
            guard localEntries.indices.contains(row) else { return nil }
            let item = localEntries[row]
            file = .local(item.url, directory: item.entry.isDirectory)
        } else {
            guard entries.indices.contains(row) else { return nil }
            let entry = entries[row]
            file = .remote(path: fullPath(entry.name), name: entry.name, directory: entry.isDirectory, left: false)
        }
        let id = UUID().uuidString
        dragFile = (id, file)
        let item = NSPasteboardItem()
        item.setString(id, forType: dragType)
        return item
    }

    private func crossPaneDrop(_ destination: NSTableView, info: NSDraggingInfo) -> DraggedFile? {
        guard connected, !busy, let dragFile,
              info.draggingPasteboard.string(forType: dragType) == dragFile.id else { return nil }
        let source = info.draggingSource as? NSTableView
        switch dragFile.file {
        case .local where source === localTable && destination === table: return dragFile.file
        case .remote where source === table && destination === localTable && (leftSession == nil || leftReady): return dragFile.file
        case .remote where source === localTable && destination === table && leftReady: return dragFile.file
        default: return nil
        }
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo,
                   proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        guard crossPaneDrop(tableView, info: info) != nil else { return [] }
        let target = dropFolderRow(in: tableView, info: info)
        tableView.setDropRow(target, dropOperation: .on)
        return .copy
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo,
                   row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        guard let file = crossPaneDrop(tableView, info: info) else { return false }
        let folder = dropFolderRow(in: tableView, info: info)
        switch file {
        case let .local(source, isDirectory):
            let target = folder >= 0 ? fullPath(entries[folder].name) : directory
            let path = (target.hasSuffix("/") ? target : target + "/") + source.lastPathComponent
            if isDirectory {
                let current = directory
                perform(L10n.text("Uploading directory…"), transfer: true, operation: { client, progress in
                    try client.uploadDirectory(source, to: path, progress: progress)
                    return try client.directory(current)
                }, completion: { [weak self] result in self?.apply(result) })
            } else {
                upload(source, to: path)
            }
        case let .remote(path, name, isDirectory, left):
            if leftSession != nil {
                let folders = left ? entries : leftEntries
                let base = left ? directory : leftDirectory
                let target = folder >= 0 ? joinPath(base, folders[folder].name) : base
                copyBetweenHosts(path: path, name: name, directory: isDirectory, fromLeft: left, into: target)
                return true
            }
            let target = folder >= 0 ? localEntries[folder].url : localDirectory
            let destination = target.appendingPathComponent(name)
            if isDirectory {
                perform(L10n.text("Downloading directory…"), transfer: true, operation: { client, progress in
                    try client.downloadDirectory(path, to: destination, progress: progress)
                }, completion: { [weak self] in self?.refreshLocal() })
            } else {
                receiveFile(path, to: destination)
            }
        }
        return true
    }

    private func dropFolderRow(in tableView: NSTableView, info: NSDraggingInfo) -> Int {
        let point = tableView.convert(info.draggingLocation, from: nil)
        let row = tableView.row(at: point)
        if tableView === localTable, leftSession != nil {
            return leftEntries.indices.contains(row) && leftEntries[row].isDirectory ? row : -1
        }
        if tableView === localTable {
            return localEntries.indices.contains(row) && localEntries[row].entry.isDirectory ? row : -1
        }
        return entries.indices.contains(row) && entries[row].isDirectory ? row : -1
    }

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession,
                   endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragFile = nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int { tableView === localTable ? (leftSession == nil ? localEntries.count : leftEntries.count) : entries.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard let column else { return nil }
        let entry = tableView === localTable ? (leftSession == nil ? localEntries[row].entry : leftEntries[row]) : entries[row]
        let id = column.identifier
        if id.rawValue == "size" {
            let value = entry.isDirectory ? "—" : entry.size.map {
                ByteCountFormatter.string(fromByteCount: Int64(clamping: $0), countStyle: .file)
            } ?? "—"
            if let field = tableView.makeView(withIdentifier: id, owner: nil) as? NSTextField {
                field.stringValue = value
                return field
            }
            let field = label(value, size: 12, color: .secondaryLabelColor)
            field.identifier = id
            return field
        }
        let symbol = entry.isDirectory ? "folder" : entry.isSymlink ? "link" : "doc"
        let cell = (tableView.makeView(withIdentifier: id, owner: nil) as? FileCell) ?? FileCell()
        cell.identifier = id
        cell.update(entry.name, symbol: symbol)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updateControls() }
}

private final class FileColumnHeader: NSTableHeaderView {
    override func draw(_ dirtyRect: NSRect) {
        guard let tableView else { return }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let fill = dark ? NSColor(srgbRed: 0.16, green: 0.18, blue: 0.24, alpha: 1)
                        : NSColor(srgbRed: 0.925, green: 0.94, blue: 0.97, alpha: 1)
        fill.setFill()
        dirtyRect.fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        for (index, column) in tableView.tableColumns.enumerated() {
            let rect = headerRect(ofColumn: index)
            let value = NSAttributedString(string: column.title, attributes: attributes)
            value.draw(at: NSPoint(x: rect.minX + 10, y: rect.midY - value.size().height / 2))
        }
    }
}

private final class FilePaneSplitView: NSSplitView {
    private var positioned = false

    override func layout() {
        super.layout()
        let extent = isVertical ? bounds.width : bounds.height
        guard !positioned, arrangedSubviews.count == 2, extent > 0 else { return }
        positioned = true
        setPosition((extent - dividerThickness) / 2, ofDividerAt: 0)
    }
}

private final class FileCell: NSView {
    private let icon = NSImageView()
    private let name = label("")

    init() {
        super.init(frame: .zero)
        icon.contentTintColor = .secondaryLabelColor
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        pin(horizontal([icon, name]), in: self)
    }

    required init?(coder: NSCoder) { nil }

    func update(_ title: String, symbol: String) {
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        name.stringValue = title
        name.toolTip = title
    }
}

final class SplitSessionView: SessionView {
    let view = NSView()
    private var primary: SessionView
    private var secondary: SessionView
    private let primaryContainer = NSView()
    private let secondaryContainer = NSView()

    init(primary: SessionView, secondary: SessionView, vertical: Bool = false) {
        self.primary = primary
        self.secondary = secondary
        let split = TerminalSplitLayout(isVertical: vertical)
        for (session, container) in [(primary, primaryContainer), (secondary, secondaryContainer)] {
            session.view.removeFromSuperview()
            pin(session.view, in: container)
            split.addSubview(container)
        }
        pin(split, in: view, inset: 6)
    }

    func focusedLeaf(for responder: NSResponder?) -> ShellView? {
        if let responderView = responder as? NSView {
            if let shell = Self.leaf(in: primary, containing: responderView) { return shell }
            if let shell = Self.leaf(in: secondary, containing: responderView) { return shell }
        }
        return Self.lastLeaf(in: secondary) ?? Self.lastLeaf(in: primary)
    }

    func removing(target: SessionView) -> (remaining: SessionView, removed: Bool) {
        if primary === target {
            primary.stop()
            secondary.view.removeFromSuperview()
            return (secondary, true)
        }
        if secondary === target {
            secondary.stop()
            primary.view.removeFromSuperview()
            return (primary, true)
        }
        if let nested = primary as? SplitSessionView {
            let result = nested.removing(target: target)
            if result.removed {
                primary = result.remaining
                replaceContent(in: primaryContainer, with: result.remaining)
                return (self, true)
            }
        }
        if let nested = secondary as? SplitSessionView {
            let result = nested.removing(target: target)
            if result.removed {
                secondary = result.remaining
                replaceContent(in: secondaryContainer, with: result.remaining)
                return (self, true)
            }
        }
        return (self, false)
    }

    func setPaneCloseHandler(_ handler: @escaping (ShellView) -> Void) {
        Self.applyCloseHandler(handler, to: primary)
        Self.applyCloseHandler(handler, to: secondary)
    }

    private func replaceContent(in container: NSView, with session: SessionView) {
        container.subviews.forEach { $0.removeFromSuperview() }
        session.view.removeFromSuperview()
        pin(session.view, in: container)
    }

    private static func applyCloseHandler(_ handler: @escaping (ShellView) -> Void, to session: SessionView) {
        if let shell = session as? ShellView {
            shell.onClosePane = { [weak shell] in
                guard let shell else { return }
                handler(shell)
            }
        } else if let split = session as? SplitSessionView {
            split.setPaneCloseHandler(handler)
        }
    }

    private static func leaf(in session: SessionView, containing view: NSView) -> ShellView? {
        guard view.isDescendant(of: session.view) else { return nil }
        if let shell = session as? ShellView { return shell }
        if let split = session as? SplitSessionView {
            return leaf(in: split.primary, containing: view) ?? leaf(in: split.secondary, containing: view)
        }
        return nil
    }

    private static func lastLeaf(in session: SessionView) -> ShellView? {
        if let shell = session as? ShellView { return shell }
        if let split = session as? SplitSessionView {
            return lastLeaf(in: split.secondary) ?? lastLeaf(in: split.primary)
        }
        return nil
    }

    func start(_ session: SSHSession) { primary.start(session) }
    func stop() { primary.stop(); secondary.stop() }
    func focus() { secondary.focus() }
    func updateAppearance() { primary.updateAppearance(); secondary.updateAppearance() }
    func updateFont() { primary.updateFont(); secondary.updateFont() }
}
