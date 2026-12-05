import Foundation

enum LinuxDistribution: String, Codable, CaseIterable {
    case openEuler, kylin, ubuntu, centos, oracle, debian, uos, rocky, rhel, arch, openSUSE, alma

    var title: String {
        switch self {
        case .openEuler: return "openEuler"
        case .kylin: return L10n.text("Kylin Linux")
        case .ubuntu: return "Ubuntu"
        case .centos: return "CentOS"
        case .oracle: return "Oracle Linux"
        case .debian: return "Debian"
        case .uos: return L10n.text("UnionTech UOS")
        case .rocky: return "Rocky Linux"
        case .rhel: return "RHEL"
        case .arch: return "Arch Linux"
        case .openSUSE: return "openSUSE"
        case .alma: return "AlmaLinux"
        }
    }

    private var aliases: [String] {
        switch self {
        case .openEuler: return ["openeuler", "open euler"]
        case .kylin: return ["kylin", "kylinos", "kylin os", "kylin linux", "银河麒麟"]
        case .ubuntu: return ["ubuntu"]
        case .centos: return ["centos", "centos stream"]
        case .oracle: return ["oracle linux", "oraclelinux"]
        case .debian: return ["debian"]
        case .uos: return ["uos", "uniontech", "uniontechos", "uniontech os", "统信", "统信uos"]
        case .rocky: return ["rocky linux", "rockylinux", "rocky"]
        case .rhel: return ["red hat enterprise linux", "redhat", "red hat", "rhel"]
        case .arch: return ["arch linux", "archlinux", "arch"]
        case .openSUSE: return ["opensuse"]
        case .alma: return ["almalinux", "alma linux"]
        }
    }

    private static let aliasesByLength = allCases.flatMap { distribution in
        distribution.aliases.map { (name: $0, distribution: distribution) }
    }.sorted { $0.name.count > $1.name.count }

    private static func normalized(_ value: String) -> String {
        value.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    private static func named(_ value: String) -> Self? {
        let name = normalized(value)
        if name.hasPrefix("银河麒麟") { return .kylin }
        if name.hasPrefix("统信") { return .uos }
        return aliasesByLength.first {
            name == $0.name || name.hasPrefix($0.name + " ")
        }?.distribution
    }

    static func hint(in value: String) -> Self? {
        if value.contains("银河麒麟") { return .kylin }
        if value.contains("统信") { return .uos }
        let words = " " + normalized(value) + " "
        return aliasesByLength.first { words.contains(" " + $0.name + " ") }?.distribution
    }

    init?(osRelease: String) {
        var fields: [String: String] = [:]
        for line in osRelease.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, ["ID", "NAME", "PRETTY_NAME"].contains(String(parts[0])) else { continue }
            var value = parts[1].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let quote = value.first, quote == "\"" || quote == "'", value.last == quote {
                value = String(value.dropFirst().dropLast())
            }
            fields[String(parts[0])] = value
        }
        let id = Self.normalized(fields["ID"] ?? "")
        let exact: Self?
        switch id {
        case "ol": exact = .oracle
        case "opensuse leap", "opensuse tumbleweed", "opensuse slowroll", "opensuse microos": exact = .openSUSE
        default: exact = Self.aliasesByLength.first { $0.name == id }?.distribution
        }
        let names = ["NAME", "PRETTY_NAME"].compactMap { fields[$0].flatMap(Self.named) }
        let rebranded = names.first { $0 == .kylin || $0 == .uos }
        let detected = rebranded ?? exact ?? names.first
        guard let detected else { return nil }
        self = detected
    }

    static func welcomeLine(_ line: String) -> Self? {
        let plain = line.replacingOccurrences(of: "\u{001B}\\[[0-?]*[ -/]*[@-~]", with: "",
                                              options: .regularExpression)
        let text = normalized(plain)
        let prefix = "welcome to "
        if text.hasPrefix(prefix) { return named(String(text.dropFirst(prefix.count))) }
        if text == "debian gnu linux" || text.hasPrefix("debian gnu linux ") { return .debian }
        return nil
    }
}

struct LinuxWelcomeDetector {
    private var line: [UInt8] = []
    private(set) var remaining = 8_192

    mutating func feed(_ bytes: ArraySlice<UInt8>) -> LinuxDistribution? {
        let chunk = bytes.prefix(remaining)
        remaining -= chunk.count
        for byte in chunk {
            if byte == 0x0A {
                if let distribution = LinuxDistribution.welcomeLine(String(decoding: line, as: UTF8.self)) {
                    remaining = 0
                    return distribution
                }
                line.removeAll(keepingCapacity: true)
            } else {
                line.append(byte)
            }
        }
        return nil
    }
}
