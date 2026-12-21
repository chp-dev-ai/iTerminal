import AppKit
import os

@objc(ITerminalDockTilePlugIn)
final class DockTilePlugIn: NSObject, NSDockTilePlugIn {
    private static let appBundleID = "com.iterminal.native"
    private static let historyKey = "recentDockHosts"
    private static let languageKey = "appLanguage"
    private static let maxRecentCount = 10
    private static let logger = Logger(subsystem: appBundleID, category: "DockTilePlugIn")

    // Retain the menu returned to Dock's XPC host because AppKit does not
    // keep a strong reference to it when dispatching menu commands.
    private var currentMenu: NSMenu?
    // Store URLs on the plug-in instance and index with NSMenuItem.tag because
    // Dock's cross-process menu bridge does not reliably preserve representedObject.
    private var recentURLs: [URL] = []

    func setDockTile(_ dockTile: NSDockTile?) {
        Self.logger.notice("setDockTile called: \(dockTile != nil, privacy: .public)")
    }

    func dockMenu() -> NSMenu? {
        let menu = NSMenu()
        let recent = NSMenu(title: localized("Recent Hosts"))
        let defaults = UserDefaults(suiteName: Self.appBundleID)
        let rawEntries = defaults?.array(forKey: Self.historyKey) as? [[String: String]] ?? []

        recentURLs = []
        for entry in rawEntries.prefix(Self.maxRecentCount) {
            guard let urlString = entry["url"],
                  let url = URL(string: urlString),
                  FileManager.default.fileExists(atPath: url.path) else {
                continue
            }
            let title = entry["title"] ?? url.deletingPathExtension().lastPathComponent
            let prefix = entry["kind"] == "sftp" ? "📁  " : "🖥  "
            let index = recentURLs.count
            recentURLs.append(url)
            let item = recent.addItem(
                withTitle: prefix + title,
                action: #selector(openRecent(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = index
        }

        if recent.items.isEmpty {
            let empty = recent.addItem(withTitle: localized("No Recent Hosts"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
        } else {
            recent.addItem(.separator())
            let clear = recent.addItem(
                withTitle: localized("Clear Menu"),
                action: #selector(clearRecent(_:)),
                keyEquivalent: ""
            )
            clear.target = self
        }

        let recentItem = NSMenuItem(title: recent.title, action: nil, keyEquivalent: "")
        recentItem.submenu = recent
        menu.addItem(recentItem)
        currentMenu = menu
        Self.logger.notice("dockMenu built with \(self.recentURLs.count, privacy: .public) recent items")
        return menu
    }

    @objc private func openRecent(_ sender: NSMenuItem) {
        let index = sender.tag
        guard recentURLs.indices.contains(index) else {
            Self.logger.error("openRecent invalid tag \(index, privacy: .public) for \(self.recentURLs.count, privacy: .public) items")
            return
        }
        let url = recentURLs[index]
        guard let appURL = targetAppURL else {
            Self.logger.error("openRecent could not resolve parent app URL")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: configuration) { app, error in
            if let error {
                Self.logger.error("NSWorkspace.open failed: \(error.localizedDescription, privacy: .public)")
            } else {
                Self.logger.notice("NSWorkspace.open succeeded: pid=\(app?.processIdentifier ?? -1, privacy: .public)")
            }
        }
    }

    @objc private func clearRecent(_ sender: NSMenuItem) {
        let urlsToDelete = recentURLs
        recentURLs.removeAll()
        for url in urlsToDelete {
            try? FileManager.default.removeItem(at: url)
        }
        guard let defaults = UserDefaults(suiteName: Self.appBundleID) else { return }
        defaults.set([[String: String]](), forKey: Self.historyKey)
        defaults.synchronize()
    }

    private var targetAppURL: URL? {
        let pluginURL = Bundle(for: Self.self).bundleURL
        let appURL = pluginURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        if appURL.pathExtension == "app" && FileManager.default.fileExists(atPath: appURL.path) {
            return appURL
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.appBundleID)
    }

    private func localized(_ key: String) -> String {
        guard let appURL = targetAppURL, let appBundle = Bundle(url: appURL) else { return key }
        let defaults = UserDefaults(suiteName: Self.appBundleID)
        let preferred = defaults?.string(forKey: Self.languageKey)
        let localization: String?
        if preferred == "zh-Hans" || preferred == "en" {
            localization = preferred
        } else {
            localization = appBundle.preferredLocalizations.first
        }
        if let localization,
           let path = appBundle.path(forResource: localization, ofType: "lproj"),
           let localizedBundle = Bundle(path: path) {
            return localizedBundle.localizedString(forKey: key, value: key, table: nil)
        }
        return appBundle.localizedString(forKey: key, value: key, table: nil)
    }
}
