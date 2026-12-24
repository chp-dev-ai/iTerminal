import AppKit
import Darwin

signal(SIGPIPE, SIG_IGN)
let environment = ProcessInfo.processInfo.environment
if environment["ITERMINAL_AUTH_SOCKET"] != nil {
    exit(PromptBroker.runHelper(environment: environment, arguments: CommandLine.arguments))
}

final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    private var workspaces = [ObjectIdentifier: Workspace]()
    private var pendingOpenURLs: [URL] = []
    private var didFinishLaunching = false
    private lazy var settingsController: SettingsWindowController = {
        let controller = SettingsWindowController()
        controller.onFontSizeChange = { [weak self] in
            self?.workspaces.values.forEach { $0.updateTerminalFont() }
        }
        return controller
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        didFinishLaunching = true
        NSApp.mainMenu = menu()
        RecentHosts.clearSystemRecentDocumentsIfNeeded()
        RecentHosts.syncDefaults()
        let urls = pendingOpenURLs
        pendingOpenURLs.removeAll()
        if !urls.isEmpty {
            openRecentHostURLs(urls)
        } else {
            openWorkspace()
        }
    }

    func application(_ sender: NSApplication, open urls: [URL]) {
        let hostURLs = urls.filter { $0.pathExtension.lowercased() == RecentHosts.fileExtension }
        guard !hostURLs.isEmpty else { return }
        if !didFinishLaunching {
            pendingOpenURLs.append(contentsOf: hostURLs)
            return
        }
        openRecentHostURLs(hostURLs)
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: L10n.text("New Window"), action: #selector(newWindow), keyEquivalent: "").target = self
        let recent = RecentHosts.loadEntries()
        let recentMenu = NSMenu(title: L10n.text("Recent Hosts"))
        for entry in recent {
            let prefix = entry.record.sessionKind == .sftp ? "📁  " : "🖥  "
            let item = recentMenu.addItem(withTitle: prefix + entry.record.title, action: #selector(openRecentHost(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = entry.url
        }
        if recent.isEmpty {
            let empty = recentMenu.addItem(withTitle: L10n.text("No Recent Hosts"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
        } else {
            recentMenu.addItem(.separator())
            recentMenu.addItem(withTitle: L10n.text("Clear Menu"), action: #selector(clearRecentHosts), keyEquivalent: "").target = self
        }
        let recentItem = NSMenuItem(title: recentMenu.title, action: nil, keyEquivalent: "")
        recentItem.submenu = recentMenu
        menu.addItem(recentItem)
        return menu
    }

    @objc private func clearRecentHosts() {
        RecentHosts.clearAll()
    }

    private func openRecentHostURLs(_ urls: [URL]) {
        let targets = urls.compactMap { RecentHosts.resolve(url: $0) }
        guard !targets.isEmpty else {
            if workspaces.isEmpty { openWorkspace() }
            return
        }
        let workspace = activeWorkspace ?? workspaces.values.first ?? openWorkspace()
        workspace.window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        for target in targets {
            workspace.connect(target.host, kind: target.kind)
        }
    }

    @objc private func openRecentHost(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        openRecentHostURLs([url])
    }

    @discardableResult
    private func openWorkspace(duplicate: Host? = nil, local: Bool = false) -> Workspace {
        let workspace = Workspace()
        let id = ObjectIdentifier(workspace)
        workspaces[id] = workspace
        workspace.onClose = { [weak self] in self?.workspaces.removeValue(forKey: id) }
        workspace.onDuplicateWindow = { [weak self] host in self?.openWorkspace(duplicate: host, local: host == nil) }
        workspace.window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let duplicate { workspace.connect(duplicate, kind: .ssh) }
        else if local { workspace.openLocal() }
        return workspace
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { workspaces.values.forEach { $0.stopSessions() } }

    private var activeWorkspace: Workspace? {
        workspaces.values.first { $0.window === NSApp.keyWindow || $0.window === NSApp.mainWindow }
    }

    @objc private func newWindow() { openWorkspace() }
    @objc private func openAbout() {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "0.3.22"
        let build = info["CFBundleVersion"] as? String ?? version
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "iTerminal",
            .applicationVersion: version,
            .version: build
        ])
    }
    @objc private func openSettings() { settingsController.present() }
    @objc private func addHost() { activeWorkspace?.addHost() }
    @objc private func openLocal() { activeWorkspace?.openLocal() }
    @objc private func focusSearch() { activeWorkspace?.focusSearch() }
    @objc private func closeActive() { activeWorkspace?.closeActive() }
    @objc private func jumpToTab() { activeWorkspace?.showTabSwitcher() }
    @objc private func duplicateTab() { activeWorkspace?.duplicateActiveTab() }
    @objc private func toggleFullScreen() { activeWorkspace?.window.toggleWorkspaceFullScreen() }

    @objc private func setTerminalScrollback(_ sender: NSMenuItem) {
        guard let selection = TerminalScrollback(rawValue: sender.tag) else { return }
        TerminalScrollback.selected = selection
        for item in sender.menu?.items ?? [] {
            item.state = item.tag == selection.rawValue ? .on : .off
        }
    }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        let application = NSMenu()
        application.addItem(withTitle: L10n.text("About iTerminal"), action: #selector(openAbout), keyEquivalent: "").target = self
        application.addItem(.separator())
        application.addItem(withTitle: L10n.text("Settings…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        application.addItem(.separator())
        application.addItem(withTitle: L10n.text("Quit iTerminal"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(NSMenuItem())
        menu.items[0].submenu = application

        let connection = NSMenu(title: L10n.text("Connect"))
        connection.addItem(withTitle: L10n.text("Add Host"), action: #selector(addHost), keyEquivalent: "n").target = self
        connection.addItem(withTitle: L10n.text("Local Terminal"), action: #selector(openLocal), keyEquivalent: "t").target = self
        connection.addItem(withTitle: L10n.text("Find Host"), action: #selector(focusSearch), keyEquivalent: "l").target = self
        connection.addItem(withTitle: L10n.text("Close Tab"), action: #selector(closeActive), keyEquivalent: "w").target = self
        connection.addItem(withTitle: L10n.text("Jump to Tab"), action: #selector(jumpToTab), keyEquivalent: "j").target = self
        let duplicate = connection.addItem(withTitle: L10n.text("Duplicate Tab"), action: #selector(duplicateTab), keyEquivalent: "d")
        duplicate.keyEquivalentModifierMask = [.command, .shift]
        duplicate.target = self
        let item = NSMenuItem()
        item.submenu = connection
        menu.addItem(item)

        let edit = NSMenu(title: L10n.text("Edit"))
        edit.addItem(withTitle: L10n.text("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: L10n.text("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L10n.text("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L10n.text("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L10n.text("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let findMenu = NSMenu(title: L10n.text("Find"))
        let findShow = findMenu.addItem(withTitle: L10n.text("Find…"), action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "f")
        findShow.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        let findNext = findMenu.addItem(withTitle: L10n.text("Find Next"), action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "g")
        findNext.tag = Int(NSFindPanelAction.next.rawValue)
        let findPrev = findMenu.addItem(withTitle: L10n.text("Find Previous"), action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "g")
        findPrev.keyEquivalentModifierMask = [.command, .shift]
        findPrev.tag = Int(NSFindPanelAction.previous.rawValue)
        let findItem = NSMenuItem(title: findMenu.title, action: nil, keyEquivalent: "")
        findItem.submenu = findMenu
        edit.addItem(findItem)
        let editItem = NSMenuItem()
        editItem.submenu = edit
        menu.addItem(editItem)

        let view = NSMenu(title: L10n.text("View"))
        let fullScreen = view.addItem(withTitle: L10n.text("Toggle Full Screen"), action: #selector(toggleFullScreen), keyEquivalent: "f")
        fullScreen.target = self
        fullScreen.keyEquivalentModifierMask = [.command, .control]
        let scrollback = NSMenu(title: L10n.text("Scrollback for New Terminals"))
        for setting in TerminalScrollback.allCases {
            let item = scrollback.addItem(withTitle: L10n.format("Lines: %lld", setting.rawValue),
                                          action: #selector(setTerminalScrollback(_:)), keyEquivalent: "")
            item.target = self
            item.tag = setting.rawValue
            item.state = setting == TerminalScrollback.selected ? .on : .off
        }
        let scrollbackItem = NSMenuItem(title: scrollback.title, action: nil, keyEquivalent: "")
        scrollbackItem.submenu = scrollback
        view.addItem(scrollbackItem)
        let viewItem = NSMenuItem()
        viewItem.submenu = view
        menu.addItem(viewItem)
        return menu
    }
}

let app = NSApplication.shared
let delegate = ApplicationDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
   let icon = NSImage(contentsOf: iconURL) {
    app.applicationIconImage = icon
}
app.run()
