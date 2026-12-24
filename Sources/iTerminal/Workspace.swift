import AppKit

private let accent = NSColor(name: nil) { appearance in
    let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    return AppTheme.selected.palette(dark: dark).accent
}

private final class WorkspaceSurface: NSView {
    enum Role { case workspace, sidebar, chrome }
    let role: Role
    init(_ role: Role = .workspace) {
        self.role = role
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let palette = AppTheme.selected.palette(dark: dark)
        let color: NSColor
        switch role {
        case .chrome: color = palette.chrome
        case .sidebar: color = palette.sidebar
        case .workspace: color = palette.workspace
        }
        layer?.backgroundColor = color.cgColor
    }
}

final class WorkspaceWindow: NSWindow {
    var titlebarButtonAt: ((NSPoint) -> NSButton?)?
    var titlebarBlankAt: ((NSPoint) -> Bool)?
    var titlebarScroll: ((NSEvent) -> Bool)?
    var titlebarDrag: ((NSButton, NSPoint, Bool) -> Bool)?
    private var fullScreenTransition = false
    private var consumeDoubleClickUp = false

    func endFullScreenTransition() { fullScreenTransition = false }

    func toggleWorkspaceFullScreen() {
        guard !fullScreenTransition else { return }
        fullScreenTransition = true
        toggleFullScreen(nil)
    }
    private weak var pressedTitlebarButton: NSButton?
    private var titlebarPressX: CGFloat = 0
    private var draggingTitlebarButton = false

    override func sendEvent(_ event: NSEvent) {
        // The full-size content view extends into AppKit's draggable title bar.
        // Handle clicks on registered controls before passing other events to AppKit.
        switch event.type {
        case .scrollWheel:
            if titlebarScroll?(event) == true { return }
        case .rightMouseDown:
            if attachedSheet == nil, let target = titlebarButtonAt?(event.locationInWindow), let menu = target.menu {
                NSMenu.popUpContextMenu(menu, with: event, for: target)
                return
            }
        case .leftMouseDown:
            if attachedSheet == nil, event.modifierFlags.contains(.control) == false,
               let button = titlebarButtonAt?(event.locationInWindow) {
                pressedTitlebarButton = button
                titlebarPressX = event.locationInWindow.x
                draggingTitlebarButton = false
                button.highlight(true)
                return
            }
            if attachedSheet == nil, event.clickCount == 2,
               event.modifierFlags.intersection([.control, .command, .option, .shift]).isEmpty,
               titlebarBlankAt?(event.locationInWindow) == true {
                consumeDoubleClickUp = true
                toggleWorkspaceFullScreen()
                return
            }
        case .leftMouseDragged:
            if let button = pressedTitlebarButton {
                if draggingTitlebarButton || abs(event.locationInWindow.x - titlebarPressX) >= 5,
                   titlebarDrag?(button, event.locationInWindow, false) == true {
                    draggingTitlebarButton = true
                    button.highlight(false)
                    return
                }
                button.highlight(titlebarButtonAt?(event.locationInWindow) === button)
                return
            }
        case .leftMouseUp:
            if consumeDoubleClickUp && event.clickCount == 2 {
                consumeDoubleClickUp = false
                return
            }
            consumeDoubleClickUp = false
            if let button = pressedTitlebarButton {
                pressedTitlebarButton = nil
                button.highlight(false)
                if draggingTitlebarButton {
                    draggingTitlebarButton = false
                    _ = titlebarDrag?(button, event.locationInWindow, true)
                } else if titlebarButtonAt?(event.locationInWindow) === button {
                    button.performClick(nil)
                }
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }
}

private final class NavigationButton: NSButton {
    private let symbol: String
    private let rowHeight: CGFloat
    var hasCloseButton = false
    var distribution: LinuxDistribution? {
        didSet { if distribution != oldValue { needsDisplay = true } }
    }
    var selected = false {
        didSet {
            guard oldValue != selected else { return }
            setAccessibilityValue(selected ? L10n.text("Current tab") : nil)
            needsDisplay = true
        }
    }

    init(_ title: String, symbol: String, height: CGFloat, target: AnyObject, action: Selector) {
        self.symbol = symbol
        rowHeight = height
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        isBordered = false
        setButtonType(.momentaryChange)
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { nil }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var textFont: NSFont { .systemFont(ofSize: 13, weight: .medium) }

    override var intrinsicContentSize: NSSize {
        let width = (title as NSString).size(withAttributes: [.font: textFont]).width
        return NSSize(width: ceil(width) + 46, height: rowHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let highlighted = cell?.isHighlighted == true
        if selected || highlighted {
            let fill = AppTheme.selected.palette(dark: dark).navSelected
            fill.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        }
        let iconRect = NSRect(x: 11, y: bounds.midY - 8, width: 16, height: 16)
        if let icon = distribution?.icon {
            icon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1,
                      respectFlipped: true, hints: nil)
        } else if let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            let ink = selected ? accent : NSColor.secondaryLabelColor
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [ink]))
            if let tinted = icon.withSymbolConfiguration(config) {
                tinted.draw(in: iconRect,
                            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        }
        let text = NSAttributedString(string: title, attributes: [.font: textFont, .foregroundColor: NSColor.labelColor])
        let textHeight = ceil(text.size().height)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let clipped = NSMutableAttributedString(attributedString: text)
        clipped.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: clipped.length))
        clipped.draw(with: NSRect(x: 34, y: (bounds.height - textHeight) / 2,
                                  width: max(0, bounds.width - (hasCloseButton ? 62 : 44)), height: textHeight + 1),
                     options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

private final class TabViewport: NSView {
    var onLayout: (() -> Void)?
    var contentWidth: CGFloat = 0
    var scrollLimit: CGFloat { max(0, contentWidth - bounds.width) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        onLayout?()
    }

    func scroll(to x: CGFloat) {
        let offset = min(max(0, x), scrollLimit)
        if bounds.minX != offset { setBoundsOrigin(NSPoint(x: offset, y: 0)) }
    }

    func reveal(_ rect: NSRect) {
        if rect.minX < bounds.minX { scroll(to: rect.minX) }
        else if rect.maxX > bounds.maxX { scroll(to: rect.maxX - bounds.width) }
    }
}

private class WorkspaceDivider: NSView {
    var strokeRect: NSRect { bounds }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let stroke = AppTheme.selected.palette(dark: dark).divider
        stroke.setFill()
        strokeRect.fill()
    }
}

private final class SidebarDivider: WorkspaceDivider {
    var onDrag: ((CGFloat, Bool) -> Void)?
    var onSetExpanded: ((Bool) -> Void)?
    var atWindowEdge = false {
        didSet { if atWindowEdge != oldValue { needsDisplay = true } }
    }
    private var dragStartX: CGFloat?

    override var strokeRect: NSRect { NSRect(x: atWindowEdge ? 4 : 0, y: 0, width: 1, height: bounds.height) }

    override func resetCursorRects() {
        if #available(macOS 15, *) {
            addCursorRect(bounds, cursor: .columnResize)
        } else {
            addCursorRect(bounds, cursor: .resizeLeftRight)
        }
    }

    override func mouseDown(with event: NSEvent) { dragStartX = event.locationInWindow.x }

    override func mouseDragged(with event: NSEvent) {
        if let dragStartX { onDrag?(event.locationInWindow.x - dragStartX, false) }
    }

    override func mouseUp(with event: NSEvent) {
        if let dragStartX { onDrag?(event.locationInWindow.x - dragStartX, true) }
        dragStartX = nil
    }

    override func accessibilityPerformIncrement() -> Bool {
        onSetExpanded?(true)
        return true
    }

    override func accessibilityPerformDecrement() -> Bool {
        onSetExpanded?(false)
        return true
    }
}

enum Skin: String, CaseIterable {
    // Keep the stored preference independent of the displayed language.
    case dark = "深色"
    case light = "浅色"
    case system = "跟随系统"

    static var selected: Self {
        get { UserDefaults.standard.string(forKey: "skin").flatMap(Self.init(rawValue:)) ?? .dark }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "skin") }
    }

    var title: String {
        switch self {
        case .dark: return L10n.text("Dark")
        case .light: return L10n.text("Light")
        case .system: return L10n.text("System")
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        case .system: return nil
        }
    }
}

private struct Tab {
    let id = UUID()
    let kind: SessionKind
    var host: Host
    var content: SessionView
    var displayTitle: String?
    var identifiedDistribution: LinuxDistribution?
    var title: String { displayTitle ?? (kind == .local || host.address.isEmpty ? kind.title : host.title) }
    var detail: String { kind == .local ? L10n.text("Login Shell") : host.detail }
    var distribution: LinuxDistribution? {
        host.linuxDistribution ?? host.detectedDistribution ?? identifiedDistribution ?? host.displayDistribution
    }
}

final class Workspace: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    let window = WorkspaceWindow(contentRect: NSRect(x: 0, y: 0, width: 1_048, height: 684),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
    private let store = HostStore()
    private var hosts: [Host]
    private var catalog = Catalog()
    private let catalogStore = CatalogStore()
    private var catalogAvailable = true
    private var groupFilter: UUID?
    private let groups = NSPopUpButton()
    private let tagPicker = NSPopUpButton()
    private var visibleHosts = [Host]()
    private var broker: PromptBroker?
    private var tabs = [Tab]()
    private var active: UUID? {
        didSet {
            guard active != oldValue else { return }
            tabToReveal = active
            guard let active else { return }
            recentTabs.removeAll { $0 == active }
            recentTabs.append(active)
        }
    }
    private var recentTabs: [UUID] = []
    private var sessionButtons: [UUID: NavigationButton] = [:]
    private var sessionCloseButtons: [UUID: NSButton] = [:]
    private var displayedSessionIDs: [UUID] = []
    private let table = HostTableView()
    private let search = PaddedSearchField()
    private let tally = label("", size: 11, color: .secondaryLabelColor)
    private let tabViewport = TabViewport()
    private let tabInsertionMarker = NSView()
    private var tabToReveal: UUID?
    private var tabSlotWidth: CGFloat = 110
    private var tabDragPoint: NSPoint?
    private var tabDragTimer: Timer?
    private var switcher: TabSwitcher?
    var onDuplicateWindow: ((Host?) -> Void)?
    var onClose: (() -> Void)?
    private let heading = label(L10n.text("Remote Hosts"), size: 19, weight: .semibold)
    private let detail = label(L10n.text("SSH and SFTP"), size: 12, color: .secondaryLabelColor)
    private let body = WorkspaceSurface()
    private let currentContent = NSView()
    private let home = NSView()
    private let vaultPage = NSView()
    private let keyTable = NSTableView()
    private var vaultVisible = false
    private var visibleKeys: [VaultKey] = []
    private let keyEmpty = label(L10n.text("No SSH keys imported"), size: 15, color: .secondaryLabelColor)
    private let summarySeparator = NSBox()
    private var workspaceSummary: NSView?
    private var contentInsets: [NSLayoutConstraint] = []
    private let emptyView = NSView()
    private let chrome = WorkspaceSurface(.chrome)
    private var fullScreenControls: NSStackView?
    private lazy var closeFullScreenWindow = button("", symbol: "xmark", target: self,
                                                    action: #selector(closeWorkspaceWindow))
    private lazy var leaveFullScreen = button("", symbol: "arrow.down.right.and.arrow.up.left",
                                              target: self, action: #selector(exitFullScreen))
    private let sidebar = WorkspaceSurface(.sidebar)
    private let sidebarDivider = SidebarDivider()
    private let expandedSidebarWidth: CGFloat = 204
    private var sidebarCollapsed = false
    private var sidebarDragWidth: CGFloat?
    private var workspaceLeading: NSLayoutConstraint?
    private var workspaceTrailing: NSLayoutConstraint?
    private let inspector = WorkspaceSurface(.sidebar)
    private var editor: HostEditor?
    private let emptyTitle = label(L10n.text("Add your first host"), size: 18, weight: .medium)
    private let emptyDetail = label(L10n.text("Open a connection from the sidebar or enter an SSH address."), size: 13, color: .secondaryLabelColor)
    private let quickMenu = NSPopUpButton(frame: .zero, pullsDown: true)
    private lazy var newLocalTab = button("", symbol: "plus", target: self, action: #selector(openLocal))
    private lazy var hostTab = NavigationButton(L10n.text("Hosts"), symbol: "server.rack", height: 32,
                                                target: self, action: #selector(showLibrary))
    private lazy var sftpTab = NavigationButton("SFTP", symbol: "folder", height: 32,
                                                target: self, action: #selector(showFileConnections))
    private lazy var hostsNavigation = NavigationButton(L10n.text("Remote Hosts"), symbol: "server.rack", height: 36,
                                                        target: self, action: #selector(homeTab))
    private lazy var vaultNavigation = NavigationButton(L10n.text("Key Library"), symbol: "key", height: 36,
                                                        target: self, action: #selector(showVault))
    private lazy var add = button(L10n.text("Add Host"), symbol: "plus", target: self, action: #selector(addHost))
    private lazy var edit: NSButton = {
        let view = button("", symbol: "square.and.pencil", target: self, action: #selector(editHost))
        view.toolTip = L10n.text("Edit Host")
        view.setAccessibilityLabel(L10n.text("Edit Host"))
        view.contentTintColor = .secondaryLabelColor
        return view
    }()
    private lazy var delete: NSButton = {
        let view = button("", symbol: "trash", target: self, action: #selector(deleteHost))
        view.toolTip = L10n.text("Delete")
        view.setAccessibilityLabel(L10n.text("Delete"))
        view.contentTintColor = .secondaryLabelColor
        return view
    }()
    private lazy var shell: NSButton = {
        let view = button("", symbol: "terminal", target: self, action: #selector(openShell))
        view.toolTip = L10n.text("Terminal")
        view.setAccessibilityLabel(L10n.text("Terminal"))
        view.bezelColor = accent
        view.keyEquivalent = ""
        return view
    }()
    private lazy var files: NSButton = {
        let view = button("", symbol: "folder", target: self, action: #selector(openFiles))
        view.toolTip = "SFTP"
        view.setAccessibilityLabel("SFTP")
        view.contentTintColor = .secondaryLabelColor
        return view
    }()
    private lazy var reconnect: NSButton = {
        let view = button("", symbol: "arrow.clockwise", target: self, action: #selector(reconnectTab))
        view.toolTip = L10n.text("Reconnect")
        view.setAccessibilityLabel(L10n.text("Reconnect"))
        return view
    }()

    override init() {
        do {
            hosts = try HostStore().load()
        } catch {
            hosts = []
            super.init()
            setup()
            add.isEnabled = false
            showError(AppError.message(L10n.format("Could not read the host list. %@", error.localizedDescription)), in: window)
            return
        }
        super.init()
        do {
            catalog = try catalogStore.load()
        } catch {
            catalogAvailable = false
            DispatchQueue.main.async { [weak self] in showError(error, in: self?.window) }
        }
        setup()
    }

    private func setup() {
        window.title = "iTerminal"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 780, height: 520)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        let root = NSView()
        window.contentView = root
        window.titlebarButtonAt = { [weak self] point in self?.titlebarButton(at: point) }
        window.titlebarBlankAt = { [weak self] point in self?.isBlankTitlebar(at: point) == true }
        window.collectionBehavior.insert(.fullScreenPrimary)
        [chrome, sidebar, body, inspector, sidebarDivider].forEach { view in
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        let leading = body.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: expandedSidebarWidth)
        workspaceLeading = leading
        let trailing = body.trailingAnchor.constraint(equalTo: root.trailingAnchor)
        workspaceTrailing = trailing
        inspector.isHidden = true
        NSLayoutConstraint.activate([
            chrome.topAnchor.constraint(equalTo: root.topAnchor),
            chrome.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            chrome.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            chrome.heightAnchor.constraint(equalToConstant: 42),
            sidebar.topAnchor.constraint(equalTo: chrome.bottomAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.trailingAnchor.constraint(equalTo: body.leadingAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: expandedSidebarWidth),
            sidebarDivider.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            sidebarDivider.widthAnchor.constraint(equalToConstant: 12),
            sidebarDivider.topAnchor.constraint(equalTo: sidebar.topAnchor),
            sidebarDivider.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
            body.topAnchor.constraint(equalTo: chrome.bottomAnchor),
            body.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            leading,
            trailing,
            inspector.widthAnchor.constraint(equalToConstant: 332),
            inspector.topAnchor.constraint(equalTo: chrome.bottomAnchor),
            inspector.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            inspector.trailingAnchor.constraint(equalTo: root.trailingAnchor)
        ])
        setupSidebar()
        setupChrome()
        setupBody()
        applySettings()
        updateGroups()
        updateTagPicker()
        updateHosts()
        updateWorkspace()
    }

    private func setupSidebar() {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
        let stack = vertical([hostsNavigation, vaultNavigation, spacer], spacing: 4)
        for row in [hostsNavigation, vaultNavigation] {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        pin(stack, in: sidebar, inset: 12)
        sidebarDivider.toolTip = L10n.text("Drag to show or hide the sidebar")
        sidebarDivider.setAccessibilityElement(true)
        sidebarDivider.setAccessibilityRole(.splitter)
        sidebarDivider.setAccessibilityLabel(L10n.text("Sidebar Divider"))
        sidebarDivider.setAccessibilityMinValue(0)
        sidebarDivider.setAccessibilityMaxValue(expandedSidebarWidth)
        sidebarDivider.onDrag = { [weak self] offset, ended in self?.dragSidebar(by: offset, ended: ended) }
        sidebarDivider.onSetExpanded = { [weak self] expanded in self?.setSidebarExpanded(expanded) }
    }

    private func setupHosts() {
        search.placeholderString = L10n.text("Search hosts or enter an SSH address")
        search.delegate = self
        search.target = self
        search.action = #selector(searchSubmitted)
        search.sendsSearchStringImmediately = false
        search.sendsWholeSearchString = true
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("host"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 80
        table.backgroundColor = .clear
        table.style = .inset
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(connectSelected)
        table.onReturn = { [weak self] in self?.openShell() }
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        groups.target = self
        groups.action = #selector(changeGroup)
        tagPicker.target = self
        tagPicker.action = #selector(changeTag)
        tagPicker.setAccessibilityLabel(L10n.text("Filter by tag"))
        tagPicker.cell?.lineBreakMode = .byTruncatingTail
        tagPicker.widthAnchor.constraint(lessThanOrEqualToConstant: 150).isActive = true
        let groupActions = NSPopUpButton(frame: .zero, pullsDown: true)
        groupActions.addItems(withTitles: [L10n.text("Groups"), L10n.text("New Group…"), L10n.text("Edit Current Group…"), L10n.text("Move Selected Host…")])
        groupActions.item(at: 0)?.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        for (index, action) in [(1, #selector(addGroup)), (2, #selector(editGroup)), (3, #selector(moveHost))] {
            groupActions.item(at: index)?.target = self
            groupActions.item(at: index)?.action = action
        }
        let filters = horizontal([add, groups, groupActions, NSView(), tally], spacing: 8)
        let content = NSView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        emptyView.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(scroll)
        content.addSubview(emptyView)
        for view in [scroll, emptyView] {
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                view.topAnchor.constraint(equalTo: content.topAnchor),
                view.bottomAnchor.constraint(equalTo: content.bottomAnchor)
            ])
        }
        let connect = button(L10n.text("Connect"), target: self, action: #selector(connectFromHostPage))
        let searchRow = horizontal([search, connect, tagPicker], spacing: 8)
        let stack = vertical([searchRow, filters, content], spacing: 12)
        for view in [searchRow, filters, content] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        pin(stack, in: home)
    }

    private func setupChrome() {
        tabViewport.onLayout = { [weak self] in self?.layoutSessionStrip() }
        window.titlebarScroll = { [weak self] event in self?.scrollSessionStrip(event) == true }
        window.titlebarDrag = { [weak self] button, point, ended in
            self?.dragSessionTab(button, to: point, ended: ended) == true
        }
        quickMenu.addItem(withTitle: L10n.text("Connect"))
        quickMenu.setAccessibilityLabel(L10n.text("New connection or terminal"))
        for (title, action) in [(L10n.text("Local Terminal"), #selector(openLocal)), (L10n.text("Quick SSH…"), #selector(quickShell)),
                                (L10n.text("Quick SFTP…"), #selector(quickFiles))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            quickMenu.menu?.addItem(item)
        }
        let between = WorkspaceDivider()
        between.widthAnchor.constraint(equalToConstant: 1).isActive = true
        between.heightAnchor.constraint(equalToConstant: 22).isActive = true
        let more = button("", symbol: "ellipsis", target: self, action: #selector(showTabSwitcher))
        more.setAccessibilityLabel(L10n.text("Jump to Tab"))
        more.toolTip = L10n.text("Jump to Tab (⌘J)")
        newLocalTab.isBordered = false
        newLocalTab.image = newLocalTab.image?.withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
        newLocalTab.imageScaling = .scaleNone
        newLocalTab.setAccessibilityLabel(L10n.text("New Local Terminal"))
        newLocalTab.toolTip = L10n.text("New Local Terminal (⌘T)")
        tabViewport.addSubview(newLocalTab)
        tabInsertionMarker.wantsLayer = true
        tabInsertionMarker.layer?.backgroundColor = NSColor.systemBlue.cgColor
        tabInsertionMarker.isHidden = true
        let header = horizontal([hostTab, sftpTab, between, tabViewport, more, quickMenu, reconnect], spacing: 6)
        header.translatesAutoresizingMaskIntoConstraints = false
        chrome.addSubview(header)
        closeFullScreenWindow.setAccessibilityLabel(L10n.text("Close Window"))
        closeFullScreenWindow.toolTip = L10n.text("Close Window")
        leaveFullScreen.setAccessibilityLabel(L10n.text("Exit Full Screen"))
        leaveFullScreen.toolTip = L10n.text("Exit Full Screen")
        let fullScreen = horizontal([closeFullScreenWindow, leaveFullScreen], spacing: 4)
        fullScreen.translatesAutoresizingMaskIntoConstraints = false
        fullScreen.isHidden = true
        fullScreenControls = fullScreen
        chrome.addSubview(fullScreen)
        closeFullScreenWindow.widthAnchor.constraint(equalToConstant: 30).isActive = true
        leaveFullScreen.widthAnchor.constraint(equalToConstant: 30).isActive = true
        NSLayoutConstraint.activate([
            fullScreen.leadingAnchor.constraint(equalTo: chrome.leadingAnchor, constant: 12),
            fullScreen.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])
        let divider = WorkspaceDivider()
        divider.translatesAutoresizingMaskIntoConstraints = false
        chrome.addSubview(divider)
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: chrome.leadingAnchor, constant: 86),
            header.trailingAnchor.constraint(equalTo: chrome.trailingAnchor, constant: -12),
            header.centerYAnchor.constraint(equalTo: chrome.centerYAnchor, constant: -0.5),
            tabViewport.heightAnchor.constraint(equalToConstant: 34),
            divider.leadingAnchor.constraint(equalTo: chrome.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: chrome.trailingAnchor),
            divider.bottomAnchor.constraint(equalTo: chrome.bottomAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    private func setupBody() {
        setupHosts()
        setupVaultPage()
        let headings = vertical([heading, detail], spacing: 4)
        let actions = [shell, files, edit, delete]
        let summary = horizontal([headings, NSView()] + actions, spacing: 8)
        let actionHeight = actions.map(\.intrinsicContentSize.height).max() ?? 0
        workspaceSummary = summary
        summarySeparator.boxType = .separator
        let stack = vertical([summary, summarySeparator, currentContent], spacing: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        body.addSubview(stack)
        contentInsets = [
            stack.topAnchor.constraint(equalTo: body.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: body.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: body.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: body.trailingAnchor, constant: -20)
        ]
        NSLayoutConstraint.activate(contentInsets + [
            summary.widthAnchor.constraint(equalTo: stack.widthAnchor),
            summary.heightAnchor.constraint(greaterThanOrEqualToConstant: actionHeight),
            summarySeparator.widthAnchor.constraint(equalTo: stack.widthAnchor),
            currentContent.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])

        let icon = NSImageView(image: NSImage(systemSymbolName: "point.3.connected.trianglepath.dotted",
                                             accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = accent
        icon.widthAnchor.constraint(equalToConstant: 45).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 45).isActive = true
        let empty = vertical([icon, emptyTitle, emptyDetail], spacing: 13)
        empty.alignment = .centerX
        empty.translatesAutoresizingMaskIntoConstraints = false
        emptyView.addSubview(empty)
        NSLayoutConstraint.activate([
            empty.centerXAnchor.constraint(equalTo: emptyView.centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: emptyView.centerYAnchor, constant: -20),
            empty.widthAnchor.constraint(lessThanOrEqualTo: emptyView.widthAnchor, constant: -18)
        ])
    }

    func applySettings() {
        let skin = Skin.selected
        window.appearance = skin.appearance
        shell.bezelColor = accent
        if let root = window.contentView {
            refreshTheme(in: root)
        }
        tabs.forEach {
            $0.content.updateAppearance()
            $0.content.updateFont()
        }
    }

    private func refreshTheme(in view: NSView) {
        view.needsDisplay = true
        if view.wantsLayer { view.layer?.setNeedsDisplay() }
        for subview in view.subviews {
            refreshTheme(in: subview)
        }
    }

    func updateTerminalFont() {
        applySettings()
    }

    private var selected: Host? {
        visibleHosts.indices.contains(table.selectedRow) ? visibleHosts[table.selectedRow] : nil
    }

    private var selectedTag: HostTag? { tagPicker.selectedItem?.representedObject as? HostTag }

    private func updateTagPicker() {
        let selectedKey = selectedTag?.key
        let options = HostTag.unique(hosts.flatMap(\.displayTags))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        tagPicker.removeAllItems()
        tagPicker.addItem(withTitle: L10n.text("All Tags"))
        for tag in options {
            let item = NSMenuItem(title: tag.name, action: nil, keyEquivalent: "")
            item.representedObject = tag
            item.image = tag.icon.image
            tagPicker.menu?.addItem(item)
            if tag.key == selectedKey { tagPicker.select(item) }
        }
        tagPicker.isEnabled = !options.isEmpty
        tagPicker.toolTip = selectedTag?.name ?? L10n.text("Filter by tag")
    }

    @objc private func changeTag() {
        tagPicker.toolTip = selectedTag?.name ?? L10n.text("Filter by tag")
        updateHosts()
        updateWorkspace()
    }

    private func updateHosts(select id: UUID? = nil) {
        let chosen = id ?? selected?.id
        let term = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let tagKey = selectedTag?.key
        visibleHosts = hosts.filter { host in
            let inGroup = groupFilter.map { catalog.contains(host.groupID, in: $0) } ?? true
            let hasTag = tagKey.map { key in host.tags?.contains { HostTag.key($0) == key } == true } ?? true
            return inGroup && hasTag
                && (term.isEmpty || [host.title, host.detail].contains(where: { $0.localizedCaseInsensitiveContains(term) }))
        }
        table.reloadData()
        if let chosen, let row = visibleHosts.firstIndex(where: { $0.id == chosen }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        } else {
            table.deselectAll(nil)
        }
        tally.stringValue = L10n.format("Hosts: %lld", visibleHosts.count)
    }

    private func titlebarButton(at point: NSPoint) -> NSButton? {
        guard chrome.bounds.contains(chrome.convert(point, from: nil)) else { return nil }
        let buttons = [hostTab, sftpTab, newLocalTab, closeFullScreenWindow, leaveFullScreen]
            + sessionCloseButtons.values + sessionButtons.values.map { $0 as NSButton }
        return buttons.first { button in
            guard button.window === window, button.isEnabled, !button.isHiddenOrHasHiddenAncestor,
                  button.bounds.contains(button.convert(point, from: nil)) else { return false }
            if button.isDescendant(of: tabViewport) {
                return tabViewport.bounds.contains(tabViewport.convert(point, from: nil))
            }
            return true
        }
    }

    private func isBlankTitlebar(at point: NSPoint) -> Bool {
        let local = chrome.convert(point, from: nil)
        guard chrome.bounds.contains(local), local.x >= 86,
              titlebarButton(at: point) == nil else { return false }
        var hit = chrome.superview.flatMap { chrome.hitTest($0.convert(point, from: nil)) }
        while let view = hit, view !== chrome {
            if view is NSControl || view is NSScroller { return false }
            hit = view.superview
        }
        return true
    }

    @objc private func closeWorkspaceWindow() { window.performClose(nil) }

    @objc private func exitFullScreen() { window.toggleWorkspaceFullScreen() }

    func windowDidEnterFullScreen(_ notification: Notification) {
        fullScreenControls?.isHidden = false
        window.endFullScreenTransition()
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        fullScreenControls?.isHidden = true
        window.endFullScreenTransition()
    }

    func windowDidFailToEnterFullScreen(_ window: NSWindow) { self.window.endFullScreenTransition() }
    func windowDidFailToExitFullScreen(_ window: NSWindow) { self.window.endFullScreenTransition() }

    private func updateSessionTabs(_ sessionTabs: [Tab]) {
        let ids = sessionTabs.map(\.id)
        if ids != displayedSessionIDs {
            displayedSessionIDs = ids
            tabViewport.subviews.forEach { $0.removeFromSuperview() }
            sessionButtons.removeAll()
            sessionCloseButtons.removeAll()
            for tab in sessionTabs {
                let open = NavigationButton(tab.title, symbol: tab.kind.symbol, height: 32,
                                            target: self, action: #selector(showTab(_:)))
                open.identifier = NSUserInterfaceItemIdentifier(tab.id.uuidString)
                open.menu = sessionMenu(for: tab.id)
                open.hasCloseButton = true
                let close = button("", symbol: "xmark", target: self, action: #selector(closeTab(_:)))
                close.identifier = open.identifier
                close.isBordered = false
                sessionButtons[tab.id] = open
                sessionCloseButtons[tab.id] = close
                tabViewport.addSubview(open)
                tabViewport.addSubview(close)
            }
            tabViewport.addSubview(newLocalTab)
            tabViewport.addSubview(tabInsertionMarker)
        }
        for tab in sessionTabs {
            guard let open = sessionButtons[tab.id], let close = sessionCloseButtons[tab.id] else { continue }
            let system = tab.distribution
            open.title = tab.title
            open.distribution = system
            open.toolTip = [tab.kind.title, tab.detail, system?.title].compactMap { $0 }.joined(separator: " · ")
            open.selected = tab.id == active
            close.setAccessibilityLabel(L10n.format("Close %@ tab", tab.title))
        }
        tabViewport.needsLayout = true
    }

    private func layoutSessionStrip() {
        let addButtonWidth: CGFloat = 34
        let count = displayedSessionIDs.count
        let available = tabViewport.bounds.width - addButtonWidth
        tabSlotWidth = min(220, max(120, available / CGFloat(max(1, count))))
        for (index, id) in displayedSessionIDs.enumerated() {
            let x = CGFloat(index) * tabSlotWidth
            let tabWidth = tabSlotWidth - 4
            sessionButtons[id]?.frame = NSRect(x: x, y: 1, width: tabWidth, height: 32)
            sessionCloseButtons[id]?.frame = NSRect(x: x + tabWidth - 24, y: 5, width: 20, height: 24)
        }
        newLocalTab.frame = NSRect(x: CGFloat(count) * tabSlotWidth, y: 5, width: addButtonWidth, height: 24)
        tabViewport.contentWidth = newLocalTab.frame.maxX
        tabViewport.scroll(to: tabViewport.bounds.minX)
        if let id = tabToReveal, let button = sessionButtons[id], tabViewport.bounds.width > 0 {
            tabToReveal = nil
            let rect = displayedSessionIDs.last == id ? button.frame.union(newLocalTab.frame) : button.frame
            tabViewport.reveal(rect)
        }
    }

    private func scrollSessionStrip(_ event: NSEvent) -> Bool {
        guard tabViewport.scrollLimit > 0,
              tabViewport.bounds.contains(tabViewport.convert(event.locationInWindow, from: nil)) else { return false }
        let delta = event.scrollingDeltaX == 0 ? event.scrollingDeltaY : event.scrollingDeltaX
        let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
        tabViewport.scroll(to: tabViewport.bounds.minX - delta * multiplier)
        return true
    }

    private func dragSessionTab(_ button: NSButton, to point: NSPoint, ended: Bool) -> Bool {
        guard let id = button.identifier.flatMap({ UUID(uuidString: $0.rawValue) }),
              sessionButtons[id] === button else { return false }
        if ended {
            tabDragTimer?.invalidate()
            tabDragTimer = nil
            tabDragPoint = nil
            tabInsertionMarker.isHidden = true
            let target = tabViewport.convert(point, from: nil)
            if tabViewport.bounds.insetBy(dx: -8, dy: -8).contains(target) {
                moveSessionTab(id, to: insertionIndex(at: target.x))
            }
        } else {
            tabDragPoint = point
            updateTabInsertion(scrollAtEdge: false)
            if tabDragTimer == nil {
                let timer = Timer(timeInterval: 0.035, repeats: true) { [weak self] _ in
                    self?.updateTabInsertion(scrollAtEdge: true)
                }
                RunLoop.main.add(timer, forMode: .common)
                tabDragTimer = timer
            }
        }
        return true
    }

    private func insertionIndex(at x: CGFloat) -> Int {
        min(displayedSessionIDs.count, max(0, Int((x / tabSlotWidth + 0.5).rounded(.down))))
    }

    private func updateTabInsertion(scrollAtEdge: Bool) {
        guard let tabDragPoint else { return }
        let point = tabViewport.convert(tabDragPoint, from: nil)
        let viewport = tabViewport.bounds
        guard viewport.insetBy(dx: -8, dy: -8).contains(point) else {
            tabInsertionMarker.isHidden = true
            return
        }
        if scrollAtEdge {
            if point.x < viewport.minX + 20 { tabViewport.scroll(to: viewport.minX - 12) }
            else if point.x > viewport.maxX - 20 { tabViewport.scroll(to: viewport.minX + 12) }
        }
        let index = insertionIndex(at: tabViewport.convert(tabDragPoint, from: nil).x)
        tabInsertionMarker.frame = NSRect(x: max(0, CGFloat(index) * tabSlotWidth - 2), y: 3, width: 2, height: 28)
        tabInsertionMarker.isHidden = false
    }

    private func moveSessionTab(_ id: UUID, to insertion: Int) {
        guard let original = displayedSessionIDs.firstIndex(of: id),
              insertion != original, insertion != original + 1,
              let from = tabs.firstIndex(where: { $0.id == id }) else { return }
        if insertion == displayedSessionIDs.count {
            let tab = tabs.remove(at: from)
            tabs.append(tab)
        } else {
            let anchor = displayedSessionIDs[insertion]
            guard let to = tabs.firstIndex(where: { $0.id == anchor }) else { return }
            let tab = tabs.remove(at: from)
            tabs.insert(tab, at: from < to ? to - 1 : to)
        }
        updateWorkspace()
    }

    private func sessionMenu(for id: UUID) -> NSMenu {
        let menu = NSMenu()
        for (title, action) in [(L10n.text("Duplicate Tab"), #selector(duplicateFromMenu(_:))),
                                (L10n.text("Duplicate in New Window"), #selector(duplicateWindowFromMenu(_:))),
                                (L10n.text("Rename"), #selector(renameFromMenu(_:))),
                                (L10n.text("Horizontal Split"), #selector(splitFromMenu(_:))),
                                (L10n.text("Vertical Split"), #selector(verticalSplitFromMenu(_:))),
                                (L10n.text("Close"), #selector(closeFromMenu(_:)))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = id.uuidString
            menu.addItem(item)
        }
        return menu
    }

    private func updateWorkspace() {
        let current = tabs.first { $0.id == active }
        hostTab.selected = current == nil
        sftpTab.selected = current?.kind == .sftp
        hostsNavigation.selected = current == nil && !vaultVisible
        vaultNavigation.selected = current == nil && vaultVisible
        updateSessionTabs(tabs.filter { $0.kind != .sftp })
        (current?.content as? FileBrowser)?.updateHosts(hosts)
        layoutPanels()
        emptyView.isHidden = !visibleHosts.isEmpty
        workspaceSummary?.isHidden = current != nil
        summarySeparator.isHidden = current != nil
        for (index, inset) in contentInsets.enumerated() {
            inset.constant = current == nil ? [16.0, -16.0, 20.0, -20.0][index] : 0
        }
        let displayed = current?.content.view ?? (vaultVisible ? vaultPage : home)
        if displayed.superview !== currentContent {
            currentContent.subviews.forEach { $0.removeFromSuperview() }
            pin(displayed, in: currentContent)
        }
        if let current {
            detail.isHidden = false
            heading.stringValue = current.title
            detail.stringValue = current.detail
            current.content.updateAppearance()
        } else {
            heading.stringValue = vaultVisible ? L10n.text("SSH Key Library") : L10n.text("Remote Hosts")
            detail.stringValue = ""
            detail.isHidden = true
            emptyTitle.stringValue = hosts.isEmpty ? L10n.text("Add your first host") : L10n.text("No matching hosts")
            if selected != nil {
                emptyDetail.stringValue = L10n.text("Open an interactive terminal or browse remote files.")
            } else {
                emptyDetail.stringValue = hosts.isEmpty ? L10n.text("Add a host or enter an SSH address.") : L10n.text("Open a host from the sidebar or enter an SSH address.")
            }
        }
        edit.isHidden = current != nil || vaultVisible || selected == nil || editor != nil
        let tagChoices = edit.isHidden ? nil : availableHostTags
        table.enumerateAvailableRowViews { rowView, row in
            (rowView.view(atColumn: 0) as? HostCell)?.setTagChoices(row == self.table.selectedRow ? tagChoices : nil)
        }
        delete.isHidden = edit.isHidden
        shell.isHidden = current != nil || vaultVisible || selected == nil || editor != nil
        files.isHidden = shell.isHidden
        reconnect.isHidden = current == nil || current?.host.address.isEmpty == true && current?.kind == .sftp
        let reconnectLabel = current?.kind == .local ? L10n.text("Restart Terminal") : L10n.text("Reconnect")
        reconnect.toolTip = reconnectLabel
        reconnect.setAccessibilityLabel(reconnectLabel)
    }

    private func showEditor(host: Host, editing: Bool) {
        let editor = HostEditor(host: host, editing: editing, keys: catalog.keys,
                                groups: orderedGroups.map { ($0.id, catalog.title($0)) })
        editor.onSave = { [weak self] update, connect in
            guard let self else { return }
            let saved = try self.save(update, editing: editing)
            self.dismissEditor()
            if connect { self.connect(saved, kind: .ssh) }
        }
        editor.onCancel = { [weak self] in self?.dismissEditor() }
        inspector.subviews.forEach { $0.removeFromSuperview() }
        pin(editor.view, in: inspector)
        self.editor = editor
        active = nil
        vaultVisible = false
        updateWorkspace()
        editor.focus()
    }

    private func dismissEditor() {
        editor?.view.removeFromSuperview()
        editor = nil
        updateWorkspace()
    }

    private func dragSidebar(by offset: CGFloat, ended: Bool) {
        guard !sidebarDivider.isHidden else { return }
        let startWidth = sidebarCollapsed ? 0 : expandedSidebarWidth
        let width = min(max(startWidth + offset, 0), expandedSidebarWidth)
        if ended {
            setSidebarExpanded(width >= expandedSidebarWidth / 2)
        } else {
            sidebarDragWidth = width
            layoutPanels()
        }
    }

    private func setSidebarExpanded(_ expanded: Bool) {
        sidebarCollapsed = !expanded
        sidebarDragWidth = nil
        layoutPanels()
    }

    private func layoutPanels() {
        let showInspector = active == nil && !vaultVisible && editor != nil
        let inFiles = tabs.contains { $0.id == active && $0.kind == .sftp }
        let canShowSidebar = (active == nil || inFiles) && (!showInspector || window.frame.width >= 1_020)
        if !canShowSidebar { sidebarDragWidth = nil }
        let preferredWidth = sidebarDragWidth ?? (sidebarCollapsed ? 0 : expandedSidebarWidth)
        let width = canShowSidebar ? preferredWidth : 0
        sidebarDivider.isHidden = !canShowSidebar
        sidebarDivider.atWindowEdge = width == 0
        sidebarDivider.setAccessibilityValue(width)
        sidebar.isHidden = width == 0
        workspaceLeading?.constant = width
        inspector.isHidden = !showInspector
        workspaceTrailing?.constant = showInspector ? -332 : 0
    }

    func windowDidResize(_ notification: Notification) { layoutPanels(); tabViewport.needsLayout = true }

    @objc private func connectFromHostPage() {
        if search.stringValue.isEmpty, let selected {
            connect(selected, kind: .ssh)
        } else if !search.stringValue.isEmpty {
            searchSubmitted()
        } else {
            quickConnect(.ssh)
        }
    }

    private func save(_ update: HostUpdate, editing: Bool) throws -> Host {
        var host = update.host
        var changed = try store.load()
        let index = changed.firstIndex { $0.id == host.id }
        let oldHost = index.map { changed[$0] }
        if editing && oldHost == nil {
            throw AppError.message(L10n.text("This host configuration has been deleted."))
        }
        host.tags = oldHost?.tags
        host.tagIcons = oldHost?.tagIcons
        let oldSecret = oldHost?.secretID
        host.secretID = oldSecret
        if !update.reuseCredential {
            host.secretID = nil
            if let credential = update.credential {
                let id = UUID()
                try Keychain.save(credential, id: id)
                host.secretID = id
            }
        }
        if let index {
            changed[index] = host
        } else {
            changed.append(host)
        }
        do {
            try store.save(changed)
        } catch {
            if oldSecret != host.secretID { cleanCredential(host.secretID) }
            throw error
        }
        hosts = changed
        if editing { RecentHosts.syncSavedHost(host) }
        if !editing { tagPicker.selectItem(at: 0) }
        updateTagPicker()
        if let oldHost, oldHost.distributionEndpoint != host.distributionEndpoint { oldHost.forgetDistribution() }
        for index in tabs.indices where tabs[index].host.id == host.id
            && tabs[index].host.distributionEndpoint == host.distributionEndpoint {
            tabs[index].host.linuxDistribution = host.linuxDistribution
        }
        search.stringValue = ""
        active = nil
        updateHosts(select: host.id)
        updateWorkspace()
        if oldSecret != host.secretID { cleanCredential(oldSecret) }
        return host
    }

    private func cleanCredential(_ id: UUID?) {
        do {
            try Keychain.delete(id)
        } catch {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let alert = NSAlert()
                alert.messageText = L10n.text("Could Not Remove Old Keychain Credentials")
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: L10n.text("Retry"))
                alert.addButton(withTitle: L10n.text("Close"))
                alert.beginSheetModal(for: self.window) { [weak self] response in
                    if response == .alertFirstButtonReturn { self?.cleanCredential(id) }
                }
            }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { tableView === keyTable ? visibleKeys.count : visibleHosts.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        if tableView === keyTable {
            let key = visibleKeys[row]
            let cell = HostCell()
            cell.update(title: key.name, subtitle: key.hasCertificate ? L10n.text("Private key and user certificate") : L10n.text("SSH Private Key"), symbol: "key")
            return cell
        }
        let id = NSUserInterfaceItemIdentifier("hostCell")
        let cell = (tableView.makeView(withIdentifier: id, owner: nil) as? HostCell) ?? HostCell()
        let host = visibleHosts[row]
        cell.identifier = id
        cell.onAddTag = { [weak self] tag in self?.addTag(tag, to: host.id) }
        cell.onRemoveTag = { [weak self] key in self?.removeTag(key, from: host.id) }
        cell.onChangeTagIcon = { [weak self] key, icon in self?.changeTagIcon(key, to: icon, on: host.id) }
        cell.update(host)
        cell.setTagChoices(row == table.selectedRow && editor == nil ? availableHostTags : nil)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        HostRowView()
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard notification.object as? NSTableView === table, active == nil, !vaultVisible else { return }
        updateWorkspace()
    }

    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSSearchField === search {
            updateHosts()
            updateWorkspace()
        }
    }

    @objc func addHost() {
        guard add.isEnabled else { return }
        showEditor(host: Host(groupID: groupFilter), editing: false)
    }

    @objc private func editHost() {
        if let selected { showEditor(host: selected, editing: true) }
    }

    private var availableHostTags: [HostTag] {
        HostTag.unique(hosts.flatMap(\.displayTags))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func addTag(_ tag: HostTag?, to id: UUID) {
        guard let tag else {
            HostTagEditor.presentNewTag(in: window) { [weak self] tag in self?.addTag(tag, to: id) }
            return
        }
        updateTags(for: id) { tags, hosts in
            guard !tags.contains(where: { $0.key == tag.key }) else { return tags }
            let shared = hosts.lazy.flatMap(\.displayTags).first { $0.key == tag.key }
            return tags + [shared ?? tag]
        }
    }

    private func removeTag(_ key: String, from id: UUID) {
        updateTags(for: id) { tags, _ in tags.filter { $0.key != key } }
    }

    private func changeTagIcon(_ key: String, to icon: HostTagIcon, on id: UUID) {
        updateTags(for: id, sharingIcons: true) { tags, _ in
            tags.map { $0.key == key ? HostTag(name: $0.name, icon: icon) : $0 }
        }
    }

    private func updateTags(for id: UUID, sharingIcons: Bool = false, _ update: ([HostTag], [Host]) -> [HostTag]) {
        do {
            var changed = try store.load()
            guard let index = changed.firstIndex(where: { $0.id == id }) else {
                throw AppError.message(L10n.text("This host configuration has been deleted."))
            }
            let previous = changed[index].displayTags
            let tags = update(previous, changed)
            if tags != previous {
                changed[index].setTags(tags)
                if sharingIcons { HostTag.applyIcons(from: tags.filter { !previous.contains($0) }, to: &changed) }
                try self.store.save(changed)
            }
            hosts = changed
            updateTagPicker()
            updateHosts(select: id)
            updateWorkspace()
        } catch {
            showError(error, in: window)
        }
    }

    @objc private func deleteHost() {
        guard let selected else { return }
        let alert = NSAlert()
        alert.messageText = L10n.format("Delete “%@”?", selected.title)
        alert.informativeText = L10n.text("This deletes the host configuration and its Keychain credentials.")
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.addButton(withTitle: L10n.text("Delete")).hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertSecondButtonReturn else { return }
            do {
                let changed = self.hosts.filter { $0.id != selected.id }
                try self.store.save(changed)
                self.hosts = changed
                RecentHosts.removeHost(id: selected.id)
                self.updateTagPicker()
                selected.forgetDistribution()
                self.updateHosts()
                self.updateWorkspace()
                self.cleanCredential(selected.secretID)
            } catch {
                showError(error, in: self.window)
            }
        }
    }

    @objc func focusSearch() {
        if active != nil || vaultVisible { homeTab() }
        window.makeFirstResponder(search)
    }

    @objc private func searchSubmitted() {
        guard !search.stringValue.isEmpty else { return }
        if let match = exactMatch {
            connect(match, kind: .ssh)
        } else if visibleHosts.count == 1, let host = visibleHosts.first {
            connect(host, kind: .ssh)
        } else {
            quickConnect(.ssh)
        }
    }

    private var exactMatch: Host? {
        let value = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return hosts.first {
            $0.title.caseInsensitiveCompare(value) == .orderedSame
                || $0.destination.caseInsensitiveCompare(value) == .orderedSame
        }
    }

    @objc private func quickShell() { quickConnect(.ssh) }
    @objc private func showFileConnections() {
        if let existing = tabs.last(where: { $0.kind == .sftp }) {
            active = existing.id
            updateWorkspace()
            existing.content.focus()
        } else {
            let tab = fileTab()
            tabs.append(tab)
            active = tab.id
            updateWorkspace()
        }
    }

    private func fileTab() -> Tab {
        let browser = FileBrowser()
        let tab = Tab(kind: .sftp, host: Host(), content: browser)
        let id = tab.id
        browser.onConnect = { [weak self] host in self?.connectFileTab(id, to: host) }
        browser.onEnterAddress = { [weak self] in self?.enterFileAddress(for: id) }
        browser.onConnectLeft = { [weak self] host in self?.connectFileTab(id, to: host, left: true) }
        browser.onEnterLeftAddress = { [weak self] in self?.enterFileAddress(for: id, left: true) }
        browser.onDistribution = { [weak self] host, system in
            self?.rememberDistribution(system, for: host, fromOSRelease: true)
        }
        browser.updateHosts(hosts)
        return tab
    }

    private func enterFileAddress(for id: UUID, left: Bool = false) {
        let alert = NSAlert()
        alert.messageText = L10n.text("Enter SFTP Host Address")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 330, height: 26))
        field.placeholderString = L10n.text("Host, user@host, or ssh://user@host:port")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: L10n.text("Connect"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            do {
                self.connectFileTab(id, to: try Host.quickConnect(field.stringValue), left: left)
            } catch {
                showError(error, in: self.window)
            }
        }
    }

    private func connectFileTab(_ id: UUID, to host: Host, left: Bool = false) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        do {
            let session = SSHSession(host: try connectionHost(host), broker: try promptBroker())
            if left { (tabs[index].content as? FileBrowser)?.startLeft(session) }
            else { tabs[index].host = host; tabs[index].content.start(session) }
            RecentHosts.record(host, kind: .sftp, savedHosts: hosts)
            updateWorkspace()
            tabs[index].content.focus()
        } catch {
            showError(error, in: window)
        }
    }

    @objc private func quickFiles() { quickConnect(.sftp) }

    private func quickConnect(_ kind: SessionKind) {
        if !search.stringValue.isEmpty {
            do {
                let host: Host
                if let exactMatch { host = exactMatch } else { host = try Host.quickConnect(search.stringValue) }
                connect(host, kind: kind)
            } catch {
                showError(error, in: window)
            }
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.format("Quick Connect · %@", kind.title)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 26))
        field.placeholderString = L10n.text("Host, user@host, or ssh://user@host:port")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: L10n.text("Connect"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            self.search.stringValue = field.stringValue
            self.updateHosts()
            self.quickConnect(kind)
        }
    }

    @objc private func connectSelected() {
        guard table.clickedRow >= 0 else { return }
        openShell()
    }
    @objc private func openShell() { if let selected { connect(selected, kind: .ssh) } }
    @objc private func openFiles() { if let selected { connect(selected, kind: .sftp) } }
    @objc private func homeTab() {
        vaultVisible = false
        showLibrary()
    }

    @objc private func showLibrary() {
        active = nil
        updateWorkspace()
        window.makeFirstResponder(vaultVisible ? keyTable : search)
    }

    @objc private func showTab(_ sender: NSButton) {
        guard let id = sender.identifier.flatMap({ UUID(uuidString: $0.rawValue) }),
              let tab = tabs.first(where: { $0.id == id }) else { return }
        active = id
        updateWorkspace()
        tab.content.focus()
    }

    @objc func showTabSwitcher() {
        if let switcher { switcher.view.removeFromSuperview(); self.switcher = nil; restoreFocus(); return }
        guard let root = window.contentView else { return }
        let items: [TabSwitcher.Item] = [
            .init(title: L10n.text("Hosts"), symbol: "server.rack") { [weak self] in self?.showLibrary() },
            .init(title: "SFTP", symbol: "folder") { [weak self] in self?.showFileConnections() }
        ] + tabs.filter { $0.kind != .sftp }.map { tab in
            .init(title: tab.title, symbol: tab.kind.symbol, distribution: tab.distribution) { [weak self, id = tab.id] in
                guard let self, let current = self.tabs.first(where: { $0.id == id }) else { return }
                self.active = current.id
                self.updateWorkspace()
                current.content.focus()
            }
        }
        let picker = TabSwitcher(items: items)
        picker.onDismiss = { [weak self] in
            self?.switcher?.view.removeFromSuperview()
            self?.switcher = nil
            self?.restoreFocus()
        }
        switcher = picker
        let panel = picker.view
        panel.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(panel, positioned: .above, relativeTo: nil)
        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            panel.topAnchor.constraint(equalTo: root.topAnchor, constant: 104),
            panel.widthAnchor.constraint(equalToConstant: 500),
            panel.heightAnchor.constraint(equalToConstant: 368)
        ])
        picker.focus()
    }

    private func restoreFocus() {
        if let current = tabs.first(where: { $0.id == active }) { current.content.focus() }
        else { window.makeFirstResponder(vaultVisible ? keyTable : search) }
    }

    private func tab(from item: NSMenuItem) -> Tab? {
        let value = item.representedObject as? String
        return tabs.first { $0.id.uuidString == value }
    }

    @objc func duplicateActiveTab() {
        guard let tab = tabs.first(where: { $0.id == active }), tab.kind != .sftp else { return }
        duplicate(tab)
    }

    private func duplicate(_ tab: Tab) {
        if tab.kind == .local { openLocal() }
        else if let host = reusableHost(for: tab) { connect(host, kind: .ssh) }
    }

    private func reusableHost(for tab: Tab) -> Host? {
        if let host = hosts.first(where: { $0.id == tab.host.id }) { return host }
        if tab.host.secretID != nil || tab.host.vaultKeyID != nil {
            showError(AppError.message(L10n.text("This host configuration has been deleted.")), in: window)
            return nil
        }
        return tab.host
    }

    @objc private func duplicateFromMenu(_ item: NSMenuItem) {
        if let tab = tab(from: item) { duplicate(tab) }
    }

    @objc private func duplicateWindowFromMenu(_ item: NSMenuItem) {
        guard let tab = tab(from: item) else { return }
        if tab.kind == .local { onDuplicateWindow?(nil) }
        else if let host = reusableHost(for: tab) { onDuplicateWindow?(host) }
    }

    @objc private func renameFromMenu(_ item: NSMenuItem) {
        guard let tab = tab(from: item) else { return }
        let alert = NSAlert()
        alert.messageText = L10n.text("Rename Tab")
        let field = NSTextField(string: tab.title)
        field.frame = NSRect(x: 0, y: 0, width: 300, height: 26)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: L10n.text("Save"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn,
                  let index = self.tabs.firstIndex(where: { $0.id == tab.id }) else { return }
            let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            self.tabs[index].displayTitle = name
            (self.tabs[index].content as? ShellView)?.suggestedFilename = name
            self.updateWorkspace()
        }
    }

    @objc private func splitFromMenu(_ item: NSMenuItem) {
        guard let tab = tab(from: item) else { return }
        split(tab: tab, vertical: false)
    }

    @objc private func verticalSplitFromMenu(_ item: NSMenuItem) {
        guard let tab = tab(from: item) else { return }
        split(tab: tab, vertical: true)
    }

    private func split(tab: Tab, vertical: Bool) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let shell = ShellView()
        shell.suggestedFilename = tab.title
        do {
            if tab.kind == .local { shell.startLocal() }
            else {
                guard let host = reusableHost(for: tab) else { return }
                trackDistribution(in: shell, host: host, tabID: tab.id)
                shell.start(SSHSession(host: try connectionHost(host), broker: try promptBroker()))
            }
            let split = SplitSessionView(primary: tab.content, secondary: shell, vertical: vertical)
            split.setPaneCloseHandler { [weak self, id = tab.id] pane in
                self?.closeSplitPane(pane, in: id)
            }
            tabs[index].content = split
            active = tab.id
            updateWorkspace()
            split.focus()
        } catch { showError(error, in: window) }
    }

    private func closeSplitPane(_ pane: ShellView, in tabID: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == tabID }),
              let split = tabs[index].content as? SplitSessionView else { return }
        let result = split.removing(target: pane)
        guard result.removed else { return }
        if let remainingShell = result.remaining as? ShellView {
            remainingShell.onClosePane = nil
        }
        tabs[index].content = result.remaining
        active = tabID
        updateWorkspace()
        result.remaining.focus()
    }

    @objc private func closeFromMenu(_ item: NSMenuItem) {
        if let tab = tab(from: item) { close(tab.id) }
    }

    @objc private func closeTab(_ sender: NSButton) {
        guard let id = sender.identifier.flatMap({ UUID(uuidString: $0.rawValue) }) else { return }
        close(id)
    }

    @objc func closeActive() {
        if let active,
           let tab = tabs.first(where: { $0.id == active }),
           let split = tab.content as? SplitSessionView,
           let pane = split.focusedLeaf(for: window.firstResponder) {
            closeSplitPane(pane, in: active)
            return
        }
        if let active { close(active) } else { window.performClose(nil) }
    }

    private func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let wasActive = active == id
        tabs.remove(at: index).content.stop()
        recentTabs.removeAll { $0 == id }
        if wasActive { active = recentTabs.last }
        updateWorkspace()
        if wasActive {
            if let content = tabs.first(where: { $0.id == active })?.content {
                content.focus()
            } else {
                window.makeFirstResponder(vaultVisible ? keyTable : search)
            }
        }
    }

    @objc private func reconnectTab() {
        guard let active else { return }
        reconnect(tabID: active)
    }

    private func reconnect(tabID: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        if tabs[index].kind == .local {
            tabs[index].content.stop()
            let content = ShellView()
            content.suggestedFilename = tabs[index].title
            content.onReconnect = { [weak self] in self?.reconnect(tabID: tabID) }
            tabs[index].content = content
            updateWorkspace()
            content.startLocal()
            content.focus()
            return
        }
        guard let broker else { return }
        let previous = tabs[index]
        if previous.host.address.isEmpty { return }
        if previous.host.secretID != nil, !hosts.contains(where: { $0.id == previous.host.id }) {
            showError(AppError.message(L10n.text("This host configuration has been deleted.")), in: window)
            return
        }
        let host = hosts.first(where: { $0.id == previous.host.id }) ?? previous.host
        if previous.kind == .sftp {
            connectFileTab(previous.id, to: host)
            return
        }
        let resolved: Host
        do {
            resolved = try connectionHost(host)
        } catch {
            showError(error, in: window)
            return
        }
        previous.content.stop()
        let content = ShellView()
        content.suggestedFilename = previous.title
        content.onReconnect = { [weak self] in self?.reconnect(tabID: previous.id) }
        trackDistribution(in: content, host: host, tabID: previous.id)
        tabs[index].host = host
        if host.distributionEndpoint != previous.host.distributionEndpoint {
            tabs[index].identifiedDistribution = nil
        }
        tabs[index].content = content
        updateWorkspace()
        content.start(SSHSession(host: resolved, broker: broker))
        content.focus()
    }

    private func trackDistribution(in shell: ShellView, host: Host, tabID: UUID) {
        shell.onDistribution = { [weak self] system in
            guard let self, let index = self.tabs.firstIndex(where: { $0.id == tabID }),
                  self.tabs[index].host.distributionEndpoint == host.distributionEndpoint else { return }
            self.tabs[index].identifiedDistribution = system
            self.rememberDistribution(system, for: host, fromOSRelease: false)
        }
    }

    private func rememberDistribution(_ system: LinuxDistribution, for host: Host, fromOSRelease: Bool) {
        if let saved = hosts.first(where: { $0.id == host.id && $0.distributionEndpoint == host.distributionEndpoint }),
           saved.rememberDistribution(system, fromOSRelease: fromOSRelease) {
            if let row = visibleHosts.firstIndex(where: { $0.id == saved.id }) {
                table.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integer: 0))
            }
            if let browser = tabs.first(where: { $0.id == active })?.content as? FileBrowser {
                browser.updateHosts(hosts)
            }
        }
        updateSessionTabs(tabs.filter { $0.kind != .sftp })
    }

    private func promptBroker() throws -> PromptBroker {
        if let broker { return broker }
        let prompt = try PromptBroker()
        prompt.window = window
        broker = prompt
        return prompt
    }

    func connect(_ host: Host, kind: SessionKind) {
        if kind == .sftp {
            showFileConnections()
            if let active { connectFileTab(active, to: host) }
            return
        }
        do {
            let resolved = try connectionHost(host)
            let prompt = try promptBroker()
            let shell = ShellView()
            let tab = Tab(kind: kind, host: host, content: shell, displayTitle: unusedTabTitle(host.title))
            shell.suggestedFilename = tab.title
            shell.onReconnect = { [weak self, id = tab.id] in self?.reconnect(tabID: id) }
            trackDistribution(in: shell, host: host, tabID: tab.id)
            tabs.append(tab)
            active = tab.id
            updateWorkspace()
            tab.content.start(SSHSession(host: resolved, broker: prompt))
            RecentHosts.record(host, kind: kind, savedHosts: hosts)
            tab.content.focus()
        } catch {
            showError(error, in: window)
        }
    }

    private func connectionHost(_ host: Host) throws -> Host {
        guard let key = host.vaultKeyID else { return host }
        guard catalog.keys.contains(where: { $0.id == key }) else {
            throw AppError.message(L10n.text("The key associated with this host is unavailable."))
        }
        var resolved = host
        resolved.secretID = key
        return resolved
    }

    private func unusedTabTitle(_ name: String) -> String {
        let titles = Set(tabs.filter { $0.kind != .sftp }.map(\.title))
        guard titles.contains(name) else { return name }
        var suffix = 2
        while titles.contains("\(name) (\(suffix))") { suffix += 1 }
        return "\(name) (\(suffix))"
    }

    @objc func openLocal() {
        let content = ShellView()
        let tab = Tab(kind: .local, host: Host(), content: content, displayTitle: unusedTabTitle(SessionKind.local.title))
        content.suggestedFilename = tab.title
        content.onReconnect = { [weak self, id = tab.id] in self?.reconnect(tabID: id) }
        tabs.append(tab)
        active = tab.id
        updateWorkspace()
        content.startLocal()
        content.focus()
    }

    func stopSessions() {
        tabDragTimer?.invalidate()
        tabDragTimer = nil
        tabDragPoint = nil
        tabs.forEach { $0.content.stop() }
        tabs.removeAll()
        recentTabs.removeAll()
        active = nil
        broker?.shutdownListener()
        broker = nil
    }

    func windowWillClose(_ notification: Notification) { stopSessions(); onClose?() }
}

private final class PaddedSearchFieldCell: NSSearchFieldCell {
    override func searchTextRect(forBounds rect: NSRect) -> NSRect {
        let base = super.searchTextRect(forBounds: rect)
        return NSRect(x: max(base.minX, 28), y: base.minY, width: max(0, base.width - max(0, 28 - base.minX)), height: base.height)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: searchTextRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: searchTextRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}

private final class PaddedSearchField: NSSearchField {
    override class var cellClass: AnyClass? {
        get { PaddedSearchFieldCell.self }
        set { super.cellClass = newValue }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.borderWidth = 1
        updateBorder()
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        updateBorder()
        return became
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        DispatchQueue.main.async { [weak self] in self?.updateBorder() }
    }

    private func updateBorder() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let focused = window?.firstResponder === currentEditor() || window?.firstResponder === self
        if focused {
            layer?.borderColor = accent.withAlphaComponent(dark ? 0.85 : 0.7).cgColor
        } else {
            layer?.borderColor = (dark ? NSColor(white: 1, alpha: 0.14) : NSColor(white: 0, alpha: 0.14)).cgColor
        }
    }
}

private final class HostRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let rect = bounds.insetBy(dx: 0, dy: 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        let fill = AppTheme.selected.palette(dark: dark).rowSelected
        fill.setFill()
        path.fill()
        let border = dark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.06)
        border.setStroke()
        path.lineWidth = 1
        path.stroke()
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let bar = NSRect(x: rect.minX, y: rect.minY, width: 3, height: rect.height)
        accent.setFill()
        bar.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

private final class TagPillView: NSView {
    init(content: NSView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 0.5
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .vertical)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3)
        ])
        updateColors()
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer?.backgroundColor = (dark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.06)).cgColor
        layer?.borderColor = (dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.09)).cgColor
    }
}

private final class HostTableView: NSTableView {
    var onReturn: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if (event.keyCode == 36 || event.keyCode == 76), selectedRow >= 0 {
            onReturn?()
        } else {
            super.keyDown(with: event)
        }
    }
}

private final class HostTagScrollView: NSScrollView {
    var acceptsTagClicks = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        acceptsTagClicks ? super.hitTest(point) : nil
    }
}

private final class HostCell: NSView {
    var onAddTag: ((HostTag?) -> Void)?
    var onRemoveTag: ((String) -> Void)?
    var onChangeTagIcon: ((String, HostTagIcon) -> Void)?
    private let icon = NSImageView()
    private let title = label("", size: 13, weight: .semibold)
    private let detail = label("", size: 11, color: .secondaryLabelColor)
    private let addTagPicker = NSPopUpButton(frame: .zero, pullsDown: true)
    private let tagScroll = HostTagScrollView()
    private lazy var tags = horizontal([addTagPicker, tagScroll], spacing: 6)
    private let tagLine = horizontal([], spacing: 10)
    private var displayTags: [HostTag] = []
    private var tagChoices: [HostTag]?

    init() {
        super.init(frame: .zero)
        icon.contentTintColor = accent
        icon.widthAnchor.constraint(equalToConstant: 23).isActive = true
        icon.heightAnchor.constraint(equalTo: icon.widthAnchor).isActive = true
        let badge = WorkspaceSurface(.sidebar)
        badge.layer?.cornerRadius = 8
        badge.layer?.borderWidth = 0.5
        badge.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        badge.widthAnchor.constraint(equalToConstant: 36).isActive = true
        badge.heightAnchor.constraint(equalToConstant: 36).isActive = true
        icon.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
        ])
        tags.isHidden = true
        addTagPicker.isHidden = true
        addTagPicker.isBordered = false
        addTagPicker.controlSize = .mini
        (addTagPicker.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        addTagPicker.setAccessibilityLabel(L10n.text("Add Tag"))
        addTagPicker.toolTip = L10n.text("Add Tag")
        tagScroll.drawsBackground = false
        tagScroll.hasHorizontalScroller = false
        tagScroll.hasVerticalScroller = false
        tagScroll.documentView = tagLine
        NSLayoutConstraint.activate([
            addTagPicker.widthAnchor.constraint(equalToConstant: 22),
            addTagPicker.heightAnchor.constraint(equalToConstant: 24),
            tagScroll.heightAnchor.constraint(equalToConstant: 26)
        ])
        let words = vertical([title, detail, tags], spacing: 3)
        words.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = horizontal([badge, words], spacing: 12)
        row.distribution = .fill
        pin(row, in: self, inset: 7)
        words.trailingAnchor.constraint(equalTo: row.trailingAnchor).isActive = true
        title.widthAnchor.constraint(lessThanOrEqualTo: words.widthAnchor).isActive = true
        detail.widthAnchor.constraint(lessThanOrEqualTo: words.widthAnchor).isActive = true
        tags.widthAnchor.constraint(equalTo: words.widthAnchor).isActive = true
    }

    required init?(coder: NSCoder) { nil }

    func update(_ host: Host) {
        update(title: host.title, subtitle: host.detail, symbol: "server.rack", distribution: host.displayDistribution)
        displayTags = host.displayTags
        updateTagControls()
        let names = displayTags.map(\.name).joined(separator: ", ")
        if !names.isEmpty { toolTip = [toolTip, names].compactMap { $0 }.joined(separator: " · ") }
    }

    func setTagChoices(_ choices: [HostTag]?) {
        guard choices != tagChoices else { return }
        tagChoices = choices
        updateTagControls()
    }

    private func updateTagControls() {
        tags.isHidden = tagChoices == nil && displayTags.isEmpty
        addTagPicker.isHidden = tagChoices == nil
        tagScroll.acceptsTagClicks = tagChoices != nil
        addTagPicker.removeAllItems()
        if let tagChoices {
            addTagPicker.addItem(withTitle: "")
            addTagPicker.item(at: 0)?.image = NSImage(systemSymbolName: "plus.circle", accessibilityDescription: nil)
            let attached = Set(displayTags.map(\.key))
            for tag in tagChoices where !attached.contains(tag.key) {
                let item = NSMenuItem(title: tag.name, action: #selector(addTag(_:)), keyEquivalent: "")
                item.image = tag.icon.image
                item.target = self
                item.representedObject = tag
                addTagPicker.menu?.addItem(item)
            }
            let create = NSMenuItem(title: L10n.text("New Tag…"), action: #selector(addTag(_:)), keyEquivalent: "")
            create.target = self
            addTagPicker.menu?.addItem(create)
        }
        tagLine.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, tag) in displayTags.enumerated() {
            let icon = tagIcon(for: tag, at: index)
            let nameLabel = label(tag.name, size: 11, color: .secondaryLabelColor)
            nameLabel.setContentHuggingPriority(.required, for: .horizontal)
            nameLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            var items: [NSView] = [icon, nameLabel]
            if tagChoices != nil {
                let remove = button("", symbol: "xmark", target: self, action: #selector(removeTag(_:)))
                remove.image = remove.image?.withSymbolConfiguration(.init(pointSize: 8.5, weight: .semibold))
                remove.isBordered = false
                remove.contentTintColor = .tertiaryLabelColor
                remove.tag = index
                let title = L10n.format("Remove tag “%@”", tag.name)
                remove.setAccessibilityLabel(title)
                remove.toolTip = title
                remove.widthAnchor.constraint(equalToConstant: 14).isActive = true
                remove.heightAnchor.constraint(equalToConstant: 14).isActive = true
                items.append(remove)
            }
            let tagView = horizontal(items, spacing: 5)
            tagView.setContentHuggingPriority(.required, for: .horizontal)
            tagView.setContentCompressionResistancePriority(.required, for: .horizontal)
            tagLine.addArrangedSubview(TagPillView(content: tagView))
        }
        tagLine.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 12)
        tagLine.layoutSubtreeIfNeeded()
        let size = tagLine.fittingSize
        tagLine.frame = NSRect(x: 0, y: max(0, (26 - size.height) / 2), width: ceil(size.width) + 20, height: max(size.height, 22))
        tagScroll.contentView.scroll(to: .zero)
    }

    private func tagIcon(for tag: HostTag, at index: Int) -> NSView {
        if tagChoices != nil {
            let picker = tag.icon.makePicker(iconOnly: true)
            picker.target = self
            picker.action = #selector(changeTagIcon(_:))
            picker.tag = index
            let title = L10n.format("Icon for “%@”", tag.name)
            picker.setAccessibilityLabel(title)
            picker.toolTip = title
            return picker
        }
        let image = NSImageView()
        image.image = tag.icon.image
        image.contentTintColor = .secondaryLabelColor
        image.widthAnchor.constraint(equalToConstant: 12).isActive = true
        image.heightAnchor.constraint(equalTo: image.widthAnchor).isActive = true
        return image
    }

    @objc private func addTag(_ item: NSMenuItem) {
        onAddTag?(item.representedObject as? HostTag)
    }

    @objc private func removeTag(_ button: NSButton) {
        if displayTags.indices.contains(button.tag) { onRemoveTag?(displayTags[button.tag].key) }
    }

    @objc private func changeTagIcon(_ picker: NSPopUpButton) {
        guard displayTags.indices.contains(picker.tag), let value = picker.selectedItem?.representedObject as? String,
              let icon = HostTagIcon(rawValue: value) else { return }
        onChangeTagIcon?(displayTags[picker.tag].key, icon)
    }

    func update(title name: String, subtitle: String, symbol: String, distribution: LinuxDistribution? = nil) {
        icon.image = distribution?.icon ?? NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.contentTintColor = distribution == nil ? accent : nil
        title.stringValue = name
        detail.stringValue = subtitle
        toolTip = distribution.map { "\(subtitle) · \($0.title)" } ?? subtitle
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

private extension Workspace {
    var orderedGroups: [HostGroup] {
        catalog.groups.sorted { catalog.title($0).localizedStandardCompare(catalog.title($1)) == .orderedAscending }
    }

    func updateGroups() {
        groups.removeAllItems()
        groups.addItem(withTitle: L10n.text("All Hosts"))
        for group in orderedGroups {
            let item = NSMenuItem(title: catalog.title(group), action: nil, keyEquivalent: "")
            item.representedObject = group.id.uuidString
            groups.menu?.addItem(item)
        }
        groups.select(groups.itemArray.first { ($0.representedObject as? String) == groupFilter?.uuidString })
        if groups.indexOfSelectedItem < 0 { groups.selectItem(at: 0) }
    }

    @objc func changeGroup() {
        groupFilter = (groups.selectedItem?.representedObject as? String).flatMap(UUID.init(uuidString:))
        active = nil
        updateHosts()
        updateWorkspace()
    }

    @objc func addGroup() { groupEditor(nil) }

    @objc func editGroup() {
        guard let group = catalog.groups.first(where: { $0.id == groupFilter }) else {
            showError(AppError.message(L10n.text("Choose a group from the menu first.")), in: window)
            return
        }
        groupEditor(group)
    }

    func groupEditor(_ original: HostGroup?) {
        guard catalogAvailable else { return }
        let alert = NSAlert()
        alert.messageText = original == nil ? L10n.text("New Host Group") : L10n.text("Edit Host Group")
        let name = NSTextField(string: original?.name ?? "")
        name.placeholderString = L10n.text("Group name")
        let parent = NSPopUpButton()
        let available = orderedGroups.filter { group in
            original.map { !catalog.contains(group.id, in: $0.id) } ?? true
        }
        parent.addItem(withTitle: L10n.text("Top Level"))
        available.forEach { parent.addItem(withTitle: catalog.title($0)) }
        let previous = original?.parent ?? (original == nil ? groupFilter : nil)
        if let index = available.firstIndex(where: { $0.id == previous }) { parent.selectItem(at: index + 1) }
        let form = vertical([name, horizontal([label(L10n.text("Parent Group")), parent])])
        form.frame = NSRect(x: 0, y: 0, width: 310, height: 62)
        name.widthAnchor.constraint(equalTo: form.widthAnchor).isActive = true
        alert.accessoryView = form
        alert.window.initialFirstResponder = name
        alert.addButton(withTitle: L10n.text("Save"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .alertFirstButtonReturn else { return }
            let title = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let parentID = available[safe: parent.indexOfSelectedItem - 1]?.id
            guard !title.isEmpty, !title.contains("/"),
                  !self.catalog.groups.contains(where: {
                      $0.id != original?.id && $0.parent == parentID && $0.name.caseInsensitiveCompare(title) == .orderedSame
                  }) else {
                showError(AppError.message(L10n.text("Enter a group name that is unique among its siblings and contains no slashes.")), in: self.window)
                return
            }
            var group = original ?? HostGroup(name: title, parent: parentID)
            group.name = title
            group.parent = parentID
            var updated = self.catalog
            if let index = updated.groups.firstIndex(where: { $0.id == group.id }) {
                updated.groups[index] = group
            } else {
                updated.groups.append(group)
            }
            do {
                try self.catalogStore.save(updated)
                self.catalog = updated
                self.groupFilter = group.id
                self.updateGroups()
                self.changeGroup()
            } catch { showError(error, in: self.window) }
        }
    }

    @objc func moveHost() {
        guard let host = selected else {
            showError(AppError.message(L10n.text("Select a host first.")), in: window)
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.format("Move “%@”", host.title)
        let choices = orderedGroups
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 27))
        picker.addItem(withTitle: L10n.text("Ungrouped"))
        choices.forEach { picker.addItem(withTitle: catalog.title($0)) }
        if let index = choices.firstIndex(where: { $0.id == host.groupID }) { picker.selectItem(at: index + 1) }
        alert.accessoryView = picker
        alert.addButton(withTitle: L10n.text("Move"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn,
                  let index = self.hosts.firstIndex(where: { $0.id == host.id }) else { return }
            var changed = self.hosts
            changed[index].groupID = choices[safe: picker.indexOfSelectedItem - 1]?.id
            do {
                try self.store.save(changed)
                self.hosts = changed
                self.groupFilter = changed[index].groupID
                self.updateGroups()
                self.updateHosts(select: host.id)
                self.updateWorkspace()
            } catch { showError(error, in: self.window) }
        }
    }

    func setupVaultPage() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("vault-key"))
        column.resizingMask = .autoresizingMask
        keyTable.addTableColumn(column)
        keyTable.headerView = nil
        keyTable.dataSource = self
        keyTable.delegate = self
        keyTable.style = .inset
        keyTable.backgroundColor = .clear
        keyTable.rowHeight = 56
        let scroll = NSScrollView()
        scroll.documentView = keyTable
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        let actions = horizontal([
            button(L10n.text("Import Key"), symbol: "plus", target: self, action: #selector(importVaultKey)),
            button(L10n.text("Rename"), target: self, action: #selector(renameSelectedVaultKey)),
            button(L10n.text("Remove"), target: self, action: #selector(removeSelectedVaultKey)),
            NSView()
        ])
        let list = NSView()
        pin(scroll, in: list)
        keyEmpty.translatesAutoresizingMaskIntoConstraints = false
        list.addSubview(keyEmpty)
        NSLayoutConstraint.activate([
            keyEmpty.centerXAnchor.constraint(equalTo: list.centerXAnchor),
            keyEmpty.centerYAnchor.constraint(equalTo: list.centerYAnchor)
        ])
        let stack = vertical([actions, list], spacing: 12)
        actions.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        list.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        pin(stack, in: vaultPage)
    }

    @objc func showVault() {
        guard catalogAvailable else { return }
        let selected = visibleKeys[safe: keyTable.selectedRow]?.id
        visibleKeys = catalog.keys.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        keyTable.reloadData()
        if let index = visibleKeys.firstIndex(where: { $0.id == selected }) {
            keyTable.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }
        keyEmpty.isHidden = !visibleKeys.isEmpty
        vaultVisible = true
        active = nil
        updateWorkspace()
    }

    @objc func renameSelectedVaultKey() {
        guard let selected = visibleKeys[safe: keyTable.selectedRow] else { return }
        renameVaultKey(selected)
    }

    @objc func removeSelectedVaultKey() {
        guard let selected = visibleKeys[safe: keyTable.selectedRow] else { return }
        removeVaultKey(selected)
    }

    @objc func importVaultKey() {
        VaultImport().show(in: window) { [weak self] key, credential in
            guard let self else { return }
            guard !self.catalog.keys.contains(where: { $0.name.caseInsensitiveCompare(key.name) == .orderedSame }) else {
                throw AppError.message(L10n.text("A key with this name already exists."))
            }
            try Keychain.save(credential, id: key.id)
            var changed = self.catalog
            changed.keys.append(key)
            do {
                try self.catalogStore.save(changed)
                self.catalog = changed
            } catch {
                self.cleanCredential(key.id)
                throw error
            }
            DispatchQueue.main.async { self.showVault() }
        }
    }

    func renameVaultKey(_ key: VaultKey) {
        let alert = NSAlert()
        alert.messageText = L10n.text("Rename Key")
        let name = NSTextField(string: key.name)
        name.frame = NSRect(x: 0, y: 0, width: 300, height: 26)
        alert.accessoryView = name
        alert.addButton(withTitle: L10n.text("Save"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn,
                  let index = self.catalog.keys.firstIndex(where: { $0.id == key.id }) else { return }
            let title = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !self.catalog.keys.contains(where: {
                $0.id != key.id && $0.name.caseInsensitiveCompare(title) == .orderedSame
            }) else {
                showError(AppError.message(L10n.text("Enter a key name that is not already in use.")), in: self.window)
                return
            }
            var changed = self.catalog
            changed.keys[index].name = title
            do {
                try self.catalogStore.save(changed)
                self.catalog = changed
                self.showVault()
            } catch { showError(error, in: self.window) }
        }
    }

    func removeVaultKey(_ key: VaultKey) {
        guard !hosts.contains(where: { $0.vaultKeyID == key.id }) else {
            showError(AppError.message(L10n.text("A host still uses this key. Change its authentication settings before removing the key.")), in: window)
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.format("Remove “%@”?", key.name)
        alert.informativeText = L10n.text("This removes the key and its Keychain credentials.")
        alert.addButton(withTitle: L10n.text("Cancel"))
        alert.addButton(withTitle: L10n.text("Remove")).hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertSecondButtonReturn else { return }
            var changed = self.catalog
            changed.keys.removeAll { $0.id == key.id }
            do {
                try self.catalogStore.save(changed)
                self.catalog = changed
                self.cleanCredential(key.id)
                self.showVault()
            } catch { showError(error, in: self.window) }
        }
    }
}
