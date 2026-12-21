import AppKit
import Foundation

struct RecentHostRecord: Codable {
    var hostID: UUID?
    var title: String
    var host: Host
    var kind: String
    var lastOpened: Date

    var sessionKind: SessionKind {
        kind == "sftp" ? .sftp : .ssh
    }
}

enum RecentHosts {
    static let fileExtension = "iterminalhost"
    static let historyKey = "recentDockHosts"
    static let maxCount = 10

    static var directory: URL {
        HostStore().file
            .deletingLastPathComponent()
            .appendingPathComponent("RecentHosts", isDirectory: true)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static func ensureDirectory() throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    private static func sanitizedBaseName(for host: Host) -> String {
        let raw = host.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = host.destination.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = raw.isEmpty ? (fallback.isEmpty ? "Host" : fallback) : raw
        let disallowed = CharacterSet(charactersIn: "/:\\\0\n\r\t").union(.controlCharacters)
        let mapped = candidate.unicodeScalars.map { disallowed.contains($0) ? "-" : String($0) }.joined()
        var cleaned = mapped
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if cleaned.isEmpty { cleaned = "Host" }
        if cleaned.count > 64 {
            cleaned = String(cleaned.prefix(64)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        }
        return cleaned.isEmpty ? "Host" : cleaned
    }

    private static func sameIdentity(_ record: RecentHostRecord, host: Host, kind: SessionKind, isSaved: Bool) -> Bool {
        guard record.sessionKind == kind else { return false }
        if isSaved {
            return record.hostID == host.id
        }
        return record.hostID == nil
            && record.host.destination.lowercased() == host.destination.lowercased()
            && record.host.port == host.port
    }

    private static func fileURL(for host: Host, kind: SessionKind, existingRecords: [(url: URL, record: RecentHostRecord)], isSaved: Bool) -> URL {
        let baseName = sanitizedBaseName(for: host)
        let base = kind == .sftp ? "\(baseName) (SFTP)" : baseName
        let target = directory.appendingPathComponent("\(base).\(fileExtension)")

        if let existing = existingRecords.first(where: { sameIdentity($0.record, host: host, kind: kind, isSaved: isSaved) }) {
            // If another host already owns the target name, keep the existing unique name.
            if existing.url.standardizedFileURL == target.standardizedFileURL {
                return target
            }
            let targetTaken = existingRecords.contains {
                $0.url.standardizedFileURL == target.standardizedFileURL
                    && !sameIdentity($0.record, host: host, kind: kind, isSaved: isSaved)
            }
            if !targetTaken {
                return target
            }
            return existing.url
        }

        if !existingRecords.contains(where: { $0.url.standardizedFileURL == target.standardizedFileURL }) {
            return target
        }

        let disambiguated = sanitizedBaseName(for: Host(name: "\(base) (\(host.destination))", address: host.address, user: host.user, port: host.port))
        var candidate = directory.appendingPathComponent("\(disambiguated).\(fileExtension)")
        var suffix = 2
        while existingRecords.contains(where: { $0.url.standardizedFileURL == candidate.standardizedFileURL }) {
            candidate = directory.appendingPathComponent("\(disambiguated) \(suffix).\(fileExtension)")
            suffix += 1
        }
        return candidate
    }

    private static func write(_ record: RecentHostRecord, to url: URL) throws {
        try ensureDirectory()
        let data = try encoder.encode(record)
        try data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        var mutableURL = url
        var values = URLResourceValues()
        values.hasHiddenExtension = true
        try? mutableURL.setResourceValues(values)
    }

    static func record(_ host: Host, kind: SessionKind, savedHosts: [Host]? = nil) {
        guard kind == .ssh || kind == .sftp, !host.address.isEmpty else { return }
        let knownHosts = savedHosts ?? ((try? HostStore().load()) ?? [])
        let isSaved = knownHosts.contains { $0.id == host.id }
        let existing = loadEntries()

        let url = fileURL(for: host, kind: kind, existingRecords: existing, isSaved: isSaved)
        let record = RecentHostRecord(
            hostID: isSaved ? host.id : nil,
            title: host.title,
            host: host,
            kind: kind == .sftp ? "sftp" : "ssh",
            lastOpened: Date()
        )

        do {
            for entry in existing where entry.url.standardizedFileURL != url.standardizedFileURL {
                if sameIdentity(entry.record, host: host, kind: kind, isSaved: isSaved) {
                    try? FileManager.default.removeItem(at: entry.url)
                }
            }
            try write(record, to: url)
            pruneExcess()
            syncDefaults()
        } catch {
            // Best-effort convenience feature; ignore filesystem failures.
        }
    }

    static func syncSavedHost(_ host: Host) {
        let existing = loadEntries()
        let matches = existing.filter { $0.record.hostID == host.id }
        guard !matches.isEmpty else { return }
        var currentEntries = existing
        var didChange = false
        for match in matches {
            let targetURL = fileURL(for: host, kind: match.record.sessionKind, existingRecords: currentEntries, isSaved: true)
            let updated = RecentHostRecord(
                hostID: host.id,
                title: host.title,
                host: host,
                kind: match.record.kind,
                lastOpened: match.record.lastOpened
            )
            do {
                try write(updated, to: targetURL)
                if match.url.standardizedFileURL != targetURL.standardizedFileURL {
                    try? FileManager.default.removeItem(at: match.url)
                }
                if let idx = currentEntries.firstIndex(where: { $0.url.standardizedFileURL == match.url.standardizedFileURL }) {
                    currentEntries[idx] = (targetURL, updated)
                }
                didChange = true
            } catch {
                // Ignore best-effort sync errors.
            }
        }
        if didChange { syncDefaults() }
    }

    static func removeHost(id: UUID) {
        for entry in loadEntries() where entry.record.hostID == id {
            try? FileManager.default.removeItem(at: entry.url)
        }
        syncDefaults()
    }

    static func clearAll() {
        for entry in loadEntries() {
            try? FileManager.default.removeItem(at: entry.url)
        }
        UserDefaults.standard.set([[String: String]](), forKey: historyKey)
        UserDefaults.standard.synchronize()
    }

    static func syncDefaults() {
        let entries = loadEntries().prefix(maxCount).map { entry in
            [
                "title": entry.record.title,
                "url": entry.url.absoluteString,
                "kind": entry.record.kind
            ]
        }
        UserDefaults.standard.set(entries, forKey: historyKey)
        UserDefaults.standard.synchronize()
    }

    static func clearSystemRecentDocumentsIfNeeded() {
        if !NSDocumentController.shared.recentDocumentURLs.isEmpty {
            NSDocumentController.shared.clearRecentDocuments(nil)
        }
    }

    static func loadEntries() -> [(url: URL, record: RecentHostRecord)] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var entries: [(url: URL, record: RecentHostRecord)] = []
        for url in urls where url.pathExtension.lowercased() == fileExtension {
            guard let data = try? Data(contentsOf: url),
                  let record = try? decoder.decode(RecentHostRecord.self, from: data) else { continue }
            entries.append((url, record))
        }
        return entries.sorted { $0.record.lastOpened > $1.record.lastOpened }
    }

    static func resolve(url: URL) -> (host: Host, kind: SessionKind)? {
        guard url.isFileURL,
              url.pathExtension.lowercased() == fileExtension,
              let data = try? Data(contentsOf: url),
              let record = try? decoder.decode(RecentHostRecord.self, from: data) else {
            return nil
        }
        if let hostID = record.hostID {
            let saved = (try? HostStore().load()) ?? []
            if let liveHost = saved.first(where: { $0.id == hostID }) {
                return (liveHost, record.sessionKind)
            }
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return (record.host, record.sessionKind)
    }

    private static func pruneExcess() {
        let entries = loadEntries()
        guard entries.count > maxCount else { return }
        for entry in entries.dropFirst(maxCount) {
            try? FileManager.default.removeItem(at: entry.url)
        }
    }
}
