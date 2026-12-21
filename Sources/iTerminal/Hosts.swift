import Foundation
import Security

enum AppError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

enum Authentication: String, Codable, CaseIterable {
    // These values are stored in existing host configurations.
    case automatic = "本机 SSH 设置"
    case password = "密码"
    case localKey = "本机私钥"
    case importedKey = "钥匙串私钥"

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if raw == "密钥库" {
            self = .importedKey
            return
        }
        guard let value = Self(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid authentication value: \(raw)")
        }
        self = value
    }

    var title: String {
        switch self {
        case .automatic: return L10n.text("OpenSSH Settings")
        case .password: return L10n.text("Password")
        case .localKey: return L10n.text("Local Private Key")
        case .importedKey: return L10n.text("Keychain Private Key")
        }
    }
}

struct Host: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var address = ""
    var user = ""
    var port: Int?
    var authentication = Authentication.automatic
    var identityPath: String?
    var secretID: UUID?
    var groupID: UUID?
    var vaultKeyID: UUID?
    var linuxDistribution: LinuxDistribution?
    var tags: [String]?
    var tagIcons: [String: String]?

    var displayTags: [HostTag] {
        (tags ?? []).map { name in
            let icon = tagIcons?[HostTag.key(name)].flatMap(HostTagIcon.init(rawValue:)) ?? .tag
            return HostTag(name: name, icon: icon)
        }
    }

    mutating func setTags(_ tags: [HostTag]) {
        let unique = HostTag.unique(tags)
        self.tags = unique.isEmpty ? nil : unique.map(\.name)
        let icons = Dictionary(uniqueKeysWithValues: unique.filter { $0.icon != .tag }.map { ($0.key, $0.icon.rawValue) })
        tagIcons = icons.isEmpty ? nil : icons
    }

    var title: String { name.isEmpty ? address : name }
    var destination: String { user.isEmpty ? address : "\(user)@\(address)" }
    var detail: String { port.flatMap { $0 == 22 ? nil : L10n.format("%@  ·  Port %@", destination, String($0)) } ?? destination }

    private var distributionCacheKey: String { "linuxDistribution.\(id.uuidString)" }

    var distributionEndpoint: String { "\(user)@\(address.lowercased())|\(port.map(String.init) ?? "")" }

    private var distributionRecord: [String: Any]? {
        let record = UserDefaults.standard.dictionary(forKey: distributionCacheKey)
        return record?["endpoint"] as? String == distributionEndpoint ? record : nil
    }

    var detectedDistribution: LinuxDistribution? {
        (distributionRecord?["distribution"] as? String).flatMap(LinuxDistribution.init(rawValue:))
    }

    var displayDistribution: LinuxDistribution? {
        linuxDistribution ?? detectedDistribution ?? LinuxDistribution.hint(in: name) ?? LinuxDistribution.hint(in: address)
    }

    @discardableResult
    func rememberDistribution(_ distribution: LinuxDistribution, fromOSRelease: Bool) -> Bool {
        let record = distributionRecord
        let verified = record?["fromOSRelease"] as? Bool == true
        guard fromOSRelease || !verified else { return false }
        guard detectedDistribution != distribution || verified != fromOSRelease else { return false }
        UserDefaults.standard.set(["endpoint": distributionEndpoint, "distribution": distribution.rawValue,
                                   "fromOSRelease": fromOSRelease], forKey: distributionCacheKey)
        return true
    }

    func forgetDistribution() { UserDefaults.standard.removeObject(forKey: distributionCacheKey) }

    var arguments: [String] {
        var values = [
            "-o", "StrictHostKeyChecking=ask",
            "-o", "VerifyHostKeyDNS=no",
            "-o", "ControlMaster=no",
            "-o", "ControlPath=none",
            "-o", "ForkAfterAuthentication=no"
        ]
        if let port { values += ["-p", String(port)] }
        if !user.isEmpty { values += ["-l", user] }
        if authentication == .localKey, let identityPath {
            values += ["-i", identityPath]
        }
        if authentication == .password {
            values += ["-o", "PreferredAuthentications=password,keyboard-interactive"]
        }
        return values
    }

    func validate() throws {
        let target = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_:%")
        let account = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        guard !address.isEmpty, !address.hasPrefix("-"),
              address.unicodeScalars.allSatisfy(target.contains),
              !user.hasPrefix("-"), user.unicodeScalars.allSatisfy(account.contains),
              port.map({ (1...65535).contains($0) }) ?? true else {
            throw AppError.message(L10n.text("Enter a valid SSH alias, hostname or IP address, username, and port."))
        }
    }

    static func quickConnect(_ input: String) throws -> Host {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("ssh ") { value = String(value.dropFirst(4)).trimmingCharacters(in: .whitespaces) }
        if value.hasPrefix("ssh://"), let url = URLComponents(string: value),
           let host = url.host, url.password == nil,
           url.path.isEmpty || url.path == "/", url.query == nil, url.fragment == nil {
            let result = Host(address: host.trimmingCharacters(in: CharacterSet(charactersIn: "[]")),
                              user: url.user ?? "", port: url.port)
            try result.validate()
            return result
        }
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count <= 2, let address = parts.last,
              parts.count != 2 || !parts[0].isEmpty else { throw AppError.message(L10n.text("Enter a host or user@host.")) }
        let result = Host(address: String(address).trimmingCharacters(in: CharacterSet(charactersIn: "[]")),
                          user: parts.count == 2 ? String(parts[0]) : "")
        try result.validate()
        return result
    }
}

enum HostTagIcon: String, CaseIterable {
    case tag, star, cloud, lock, shield, hammer, globe, bolt
    case server = "server.rack"
    case database = "cylinder"
}

struct HostTag: Equatable {
    var name: String
    var icon: HostTagIcon = .tag
    var key: String { Self.key(name) }

    static func key(_ name: String) -> String { name.lowercased() }

    static func unique(_ tags: [HostTag]) -> [HostTag] {
        var seen = Set<String>()
        return tags.filter { seen.insert($0.key).inserted }
    }

    static func applyIcons(from tags: [HostTag], to hosts: inout [Host]) {
        guard !tags.isEmpty else { return }
        let icons = Dictionary(uniqueKeysWithValues: unique(tags).map { ($0.key, $0.icon) })
        for index in hosts.indices {
            let original = hosts[index].displayTags
            let updated = original.map { tag in HostTag(name: tag.name, icon: icons[tag.key] ?? tag.icon) }
            if updated != original { hosts[index].setTags(updated) }
        }
    }
}

struct Credential: Codable {
    var password: String?
    var privateKey: Data?
    var passphrase: String?
    var publicKey: String?
    var certificate: String?
}

enum Keychain {
    private static let service = "com.iterminal.native.credentials"
    private static let sessionReads = DispatchQueue(label: "com.iterminal.native.keychain-read")
    private static let cacheLock = NSLock()
    private static var sessionCache: [UUID: Credential] = [:]
    private static var revision = 0

    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString]
    }

    private static func importedKeyFile(for id: UUID) -> URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("com.iterminal.native", isDirectory: true)
            .appendingPathComponent("ImportedKeys", isDirectory: true)
            .appendingPathComponent(id.uuidString)
    }

    static func save(_ credential: Credential, id: UUID) throws {
        var request = query(id)
        request[kSecValueData as String] = try JSONEncoder().encode(credential)
        let status = SecItemAdd(request as CFDictionary, nil)
        guard status == errSecSuccess else { throw error(status) }
    }

    static func read(_ id: UUID?) throws -> Credential? {
        guard let id else { return nil }
        var request = query(id)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound,
           let data = try? Data(contentsOf: importedKeyFile(for: id)) {
            return try JSONDecoder().decode(Credential.self, from: data)
        }
        guard status == errSecSuccess, let data = result as? Data else { throw error(status) }
        return try JSONDecoder().decode(Credential.self, from: data)
    }

    static func readForSession(_ id: UUID?) throws -> Credential? {
        guard let id else { return nil }
        return try sessionReads.sync {
            cacheLock.lock()
            let cached = sessionCache[id]
            let generation = revision
            cacheLock.unlock()
            if let cached { return cached }
            guard let credential = try read(id) else { return nil }
            cacheLock.lock()
            defer { cacheLock.unlock() }
            if generation == revision { sessionCache[id] = credential }
            return credential
        }
    }

    static func saveVerifiedPassphrase(_ passphrase: String, for id: UUID) throws {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard var credential = sessionCache[id], credential.privateKey != nil else {
            throw AppError.message(L10n.text("The key entry changed. Reconnect before saving the passphrase."))
        }
        credential.passphrase = passphrase
        let data = try JSONEncoder().encode(credential)
        let changes = [kSecValueData as String: data]
        let status = SecItemUpdate(query(id) as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound, FileManager.default.fileExists(atPath: importedKeyFile(for: id).path) {
            try data.write(to: importedKeyFile(for: id), options: .atomic)
        } else {
            guard status == errSecSuccess else { throw error(status) }
        }
        revision += 1
        sessionCache[id] = credential
    }

    static func delete(_ id: UUID?) throws {
        guard let id else { return }
        let status = SecItemDelete(query(id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw error(status) }
        try? FileManager.default.removeItem(at: importedKeyFile(for: id))
        cacheLock.lock()
        revision += 1
        sessionCache.removeValue(forKey: id)
        cacheLock.unlock()
        PromptBroker.forgetKey(id)
    }

    private static func error(_ status: OSStatus) -> AppError {
        .message(L10n.format("Keychain: %@", SecCopyErrorMessageString(status, nil) as String? ?? String(status)))
    }
}

struct HostStore {
    let file: URL

    init() {
        file = URL.applicationSupportDirectory
            .appendingPathComponent("com.iterminal.native", isDirectory: true)
            .appendingPathComponent("hosts.json")
    }

    func load() throws -> [Host] {
        do {
            return try JSONDecoder().decode([Host].self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    func save(_ hosts: [Host]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(hosts).write(to: file, options: .atomic)
    }
}
