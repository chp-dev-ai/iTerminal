import Darwin
import Foundation

private enum PacketType: UInt8 {
    case initialize = 1, version, open, close, read, write
    case lstat = 7, fstat, setstat, fsetstat, opendir, readdir, remove, mkdir, rmdir, realpath, stat, rename
    case status = 101, handle, data, name, attributes
    case extended = 200
}

private struct Packet {
    var data = Data()
    private var offset = 0

    init(_ data: Data = Data()) { self.data = data }

    mutating func byte(_ value: UInt8) { data.append(value) }

    mutating func number<T: FixedWidthInteger>(_ value: T) {
        var bigEndian = value.bigEndian
        withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
    }

    mutating func bytes(_ value: Data) {
        number(UInt32(value.count))
        data.append(value)
    }

    mutating func string(_ value: String) { bytes(Data(value.utf8)) }

    mutating func readNumber<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        let size = MemoryLayout<T>.size
        guard offset + size <= data.count else { throw malformed() }
        var value: T = 0
        for byte in data[offset..<(offset + size)] { value = (value << 8) | T(byte) }
        offset += size
        return value
    }

    mutating func readBytes() throws -> Data {
        let size = Int(try readNumber(UInt32.self))
        guard offset + size <= data.count else { throw malformed() }
        defer { offset += size }
        return data.subdata(in: offset..<(offset + size))
    }

    mutating func readString() throws -> String {
        guard let value = String(data: try readBytes(), encoding: .utf8) else {
            throw AppError.message(L10n.text("The remote path cannot be represented in UTF-8."))
        }
        return value
    }

    mutating func skipString() throws { _ = try readBytes() }
    var hasMore: Bool { offset < data.count }
}

private func malformed() -> AppError { .message(L10n.text("The server returned invalid SFTP data.")) }

private struct SFTPStatus: LocalizedError {
    let code: UInt32
    let message: String

    var errorDescription: String? {
        L10n.format("SFTP %u: %@", code, message.isEmpty ? L10n.text("Remote operation failed") : message)
    }
}

struct RemoteEntry {
    let name: String
    let size: UInt64?
    let kind: UInt32?
    var isDirectory: Bool { kind == 0o040000 }
    var isSymlink: Bool { kind == 0o120000 }
}

private struct Attributes {
    var size: UInt64?
    var kind: UInt32?

    init(_ packet: inout Packet) throws {
        let flags = try packet.readNumber(UInt32.self)
        if flags & 1 != 0 { size = try packet.readNumber(UInt64.self) }
        if flags & 2 != 0 { _ = try packet.readNumber(UInt64.self) }
        if flags & 4 != 0 { kind = try packet.readNumber(UInt32.self) & 0o170000 }
        if flags & 8 != 0 { _ = try packet.readNumber(UInt64.self) }
        if flags & 0x80000000 != 0 {
            let count = try packet.readNumber(UInt32.self)
            guard count <= 4_096 else { throw malformed() }
            for _ in 0..<count {
                try packet.skipString()
                try packet.skipString()
            }
        }
    }
}

final class SFTPClient {
    private let input: FileHandle
    private let output: FileHandle
    private var nextID: UInt32 = 0
    private var extensions = Set<String>()
    private let diagnostics: Diagnostics?
    private static let blockSize = 32 * 1024

    init(input: FileHandle, output: FileHandle, diagnostics: Diagnostics? = nil) throws {
        self.input = input
        self.output = output
        self.diagnostics = diagnostics
        var start = Packet()
        start.byte(PacketType.initialize.rawValue)
        start.number(UInt32(3))
        try send(start)
        var response = try receive()
        guard try response.readNumber(UInt8.self) == PacketType.version.rawValue,
              try response.readNumber(UInt32.self) == 3 else {
            throw AppError.message(L10n.text("The server did not negotiate SFTP v3."))
        }
        while response.hasMore {
            let name = try response.readString()
            let version = try response.readString()
            if version == "1" { extensions.insert(name) }
        }
    }

    func directory(_ path: String) throws -> (String, [RemoteEntry]) {
        var request = Packet()
        request.string(path)
        var canonical = try response(.realpath, request, expecting: .name)
        guard try canonical.readNumber(UInt32.self) == 1 else { throw malformed() }
        let target = try canonical.readString()
        var open = try response(.opendir, pathRequest(target), expecting: .handle)
        let handle = try open.readBytes()
        return try withHandle(handle) {
            var list = [RemoteEntry]()
            while true {
                var item: Packet
                do {
                    item = try response(.readdir, handleRequest(handle), expecting: .name)
                } catch let status as SFTPStatus where status.code == 1 {
                    break
                }
                let count = try item.readNumber(UInt32.self)
                guard count > 0, count <= 65_536, list.count + Int(count) <= 100_000 else {
                    throw AppError.message(L10n.text("The directory has too many entries or the response is invalid."))
                }
                for _ in 0..<count {
                    let name = try item.readString()
                    try item.skipString()
                    let info = try Attributes(&item)
                    guard name != ".", name != ".." else { continue }
                    guard !name.isEmpty, !name.contains("/"), !name.contains("\0") else { throw malformed() }
                    list.append(RemoteEntry(name: name, size: info.size, kind: info.kind))
                }
            }
            return (target, list.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            })
        }
    }

    func linuxDistribution(releasePaths: [String] = ["/etc/os-release", "/usr/lib/os-release"]) -> LinuxDistribution? {
        for path in releasePaths {
            do {
                var packet = try response(.stat, pathRequest(path), expecting: .attributes)
                let attributes = try Attributes(&packet)
                guard attributes.kind == 0o100000, let size = attributes.size, size <= 16_384 else { return nil }
                let handle = try openFile(path, flags: 1)
                let content = try withHandle(handle) {
                    var data = Data()
                    while data.count < size {
                        var request = handleRequest(handle)
                        request.number(UInt64(data.count))
                        request.number(UInt32(size - UInt64(data.count)))
                        var packet = try response(.read, request, expecting: .data)
                        let bytes = try packet.readBytes()
                        guard !bytes.isEmpty, UInt64(bytes.count + data.count) <= size else { throw malformed() }
                        data.append(bytes)
                    }
                    return data
                }
                return String(data: content, encoding: .utf8).flatMap(LinuxDistribution.init(osRelease:))
            } catch let error as SFTPStatus where error.code == 2 {
                continue
            } catch {
                return nil
            }
        }
        return nil
    }

    func isDirectory(_ path: String) throws -> Bool {
        var packet = try response(.stat, pathRequest(path), expecting: .attributes)
        return try Attributes(&packet).kind == 0o040000
    }

    func exists(_ path: String) throws -> Bool {
        do {
            _ = try response(.lstat, pathRequest(path), expecting: .attributes)
            return true
        } catch let status as SFTPStatus where status.code == 2 {
            return false
        }
    }

    func makeDirectory(_ path: String) throws {
        var request = pathRequest(path)
        request.number(UInt32(4))
        request.number(UInt32(0o700))
        _ = try response(.mkdir, request, expecting: .status)
    }

    func rename(_ source: String, to destination: String) throws {
        guard try !exists(destination) else { throw AppError.message(L10n.text("An item with this name already exists.")) }
        var request = pathRequest(source)
        request.string(destination)
        _ = try response(.rename, request, expecting: .status)
    }

    func remove(_ path: String, directory: Bool) throws {
        _ = try response(directory ? .rmdir : .remove, pathRequest(path), expecting: .status)
    }

    func copy(_ source: String, directory: Bool, to destination: String, on peer: SFTPClient,
              progress: (UInt64, UInt64?) throws -> Void) throws {
        guard try !peer.exists(destination) else { throw AppError.message(L10n.text("An item with this name already exists at the destination.")) }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("iTerminal-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: scratch) }
        let stage = scratch.appendingPathComponent("transfer")
        var downloaded: UInt64 = 0
        let inbound: (UInt64, UInt64?) throws -> Void = { amount, _ in
            downloaded = amount
            try progress(amount, nil)
        }
        if directory { try downloadDirectory(source, to: stage, progress: inbound) }
        else { try download(source, to: stage, replace: false, progress: inbound) }
        let outbound: (UInt64, UInt64?) throws -> Void = { amount, _ in
            try progress(downloaded + amount, nil)
        }
        if directory { try peer.uploadDirectory(stage, to: destination, progress: outbound) }
        else { try peer.upload(stage, to: destination, replace: false, progress: outbound) }
    }

    func uploadDirectory(_ source: URL, to destination: String,
                         progress: (UInt64, UInt64?) throws -> Void) throws {
        guard try !exists(destination) else { throw AppError.message(L10n.text("An item with this name already exists on the remote host. Choose another directory.")) }
        let parent = (destination as NSString).deletingLastPathComponent
        let stage = child(".iterminal-\(UUID().uuidString)", in: parent)
        var created: [(path: String, directory: Bool)] = []
        var committed = false
        var transferred: UInt64 = 0
        defer {
            if !committed {
                for entry in created.reversed() {
                    _ = try? response(entry.directory ? .rmdir : .remove, pathRequest(entry.path), expecting: .status)
                }
            }
        }

        func copy(_ local: URL, _ remote: String, depth: Int) throws {
            try progress(transferred, nil)
            guard depth < 128 else { throw AppError.message(L10n.text("The directory is nested too deeply.")) }
            let values = try local.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw AppError.message(L10n.format("The directory contains a symbolic link: %@", local.lastPathComponent)) }
            if values.isDirectory == true {
                var request = pathRequest(remote)
                request.number(UInt32(4))
                request.number(UInt32(0o700))
                _ = try response(.mkdir, request, expecting: .status)
                created.append((remote, true))
                for file in try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil) {
                    try copy(file, child(file.lastPathComponent, in: remote), depth: depth + 1)
                }
            } else {
                guard values.isRegularFile == true else { throw AppError.message(L10n.format("The directory contains a special file: %@", local.lastPathComponent)) }
                var sent: UInt64 = 0
                try upload(local, to: remote, replace: false) { amount, _ in
                    sent = amount
                    try progress(transferred + amount, nil)
                }
                created.append((remote, false))
                transferred += sent
            }
        }

        try copy(source, stage, depth: 0)
        try progress(transferred, nil)
        var request = pathRequest(stage)
        request.string(destination)
        _ = try response(.rename, request, expecting: .status)
        committed = true
    }

    func downloadDirectory(_ source: String, to destination: URL,
                           progress: (UInt64, UInt64?) throws -> Void) throws {
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw AppError.message(L10n.text("An item with this name already exists locally. Choose another directory."))
        }
        let stage = destination.deletingLastPathComponent().appendingPathComponent(".iterminal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: stage) }
        var transferred: UInt64 = 0

        func copy(_ remote: String, _ local: URL, depth: Int) throws {
            try progress(transferred, nil)
            guard depth < 128 else { throw AppError.message(L10n.text("The directory is nested too deeply.")) }
            let (_, files) = try directory(remote)
            for file in files {
                let sourceFile = child(file.name, in: remote)
                let localFile = local.appendingPathComponent(file.name)
                guard !file.isSymlink else { throw AppError.message(L10n.format("The directory contains a symbolic link: %@", file.name)) }
                if file.isDirectory {
                    try FileManager.default.createDirectory(at: localFile, withIntermediateDirectories: false,
                                                           attributes: [.posixPermissions: 0o700])
                    try copy(sourceFile, localFile, depth: depth + 1)
                } else {
                    var received: UInt64 = 0
                    try download(sourceFile, to: localFile, replace: false) { amount, _ in
                        received = amount
                        try progress(transferred + amount, nil)
                    }
                    transferred += received
                }
            }
        }

        try copy(source, stage, depth: 0)
        try progress(transferred, nil)
        guard renamex_np(stage.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw AppError.message(L10n.format("Could not save directory: %@", String(cString: strerror(errno))))
        }
    }

    private func child(_ name: String, in path: String) -> String {
        path.isEmpty || path.hasSuffix("/") ? path + name : path + "/" + name
    }

    func download(_ source: String, to destination: URL, replace: Bool,
                  progress: (UInt64, UInt64?) throws -> Void) throws {
        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".iterminal-\(UUID().uuidString)")
        let descriptor = open(staging.path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw AppError.message(L10n.text("Could not create the local download file.")) }
        let local = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer {
            try? local.close()
            try? FileManager.default.removeItem(at: staging)
        }
        let handle = try openFile(source, flags: 1)
        try withHandle(handle) {
            var attributes = try response(.fstat, handleRequest(handle), expecting: .attributes)
            let remote = try Attributes(&attributes)
            if let kind = remote.kind, kind != 0o100000 { throw AppError.message(L10n.text("Select a regular file to download.")) }
            var offset: UInt64 = 0
            try progress(offset, remote.size)
            while true {
                var request = handleRequest(handle)
                request.number(offset)
                request.number(UInt32(Self.blockSize))
                let bytes: Data
                do {
                    var packet = try response(.read, request, expecting: .data)
                    bytes = try packet.readBytes()
                } catch let status as SFTPStatus where status.code == 1 {
                    break
                }
                guard !bytes.isEmpty, bytes.count <= Self.blockSize else { throw malformed() }
                try local.write(contentsOf: bytes)
                offset += UInt64(bytes.count)
                try progress(offset, remote.size)
            }
            if let size = remote.size, size != offset { throw AppError.message(L10n.text("The remote file size changed during transfer.")) }
        }
        try local.close()
        let result = replace ? Darwin.rename(staging.path, destination.path)
            : renamex_np(staging.path, destination.path, UInt32(RENAME_EXCL))
        guard result == 0 else { throw AppError.message(L10n.format("Could not save download: %@", String(cString: strerror(errno)))) }
    }

    func upload(_ source: URL, to destination: String, replace: Bool,
                progress: (UInt64, UInt64?) throws -> Void) throws {
        if replace && !extensions.contains("posix-rename@openssh.com") {
            throw AppError.message(L10n.text("The server does not support safe replacement. Choose a new filename."))
        }
        let descriptor = open(source.path, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { throw AppError.message(L10n.text("Could not open the local file for upload.")) }
        let local = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? local.close() }
        var metadata = Darwin.stat()
        guard fstat(local.fileDescriptor, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG else {
            throw AppError.message(L10n.text("Select a regular file to upload."))
        }
        let total = UInt64(metadata.st_size)
        let folder = (destination as NSString).deletingLastPathComponent
        let staging = (folder.isEmpty ? "" : folder + "/") + ".iterminal-\(UUID().uuidString)"
        let handle = try openFile(staging, flags: 2 | 8 | 32, permissions: 0o600)
        var committed = false
        defer {
            if !committed { _ = try? response(.remove, pathRequest(staging), expecting: .status) }
        }
        try withHandle(handle) {
            var offset: UInt64 = 0
            try progress(offset, total)
            while let data = try local.read(upToCount: Self.blockSize), !data.isEmpty {
                var request = handleRequest(handle)
                request.number(offset)
                request.bytes(data)
                _ = try response(.write, request, expecting: .status)
                offset += UInt64(data.count)
                try progress(offset, total)
            }
            if total != offset { throw AppError.message(L10n.text("The local file size changed during transfer.")) }
        }
        var request = Packet()
        if replace { request.string("posix-rename@openssh.com") }
        request.string(staging)
        request.string(destination)
        _ = try response(replace ? .extended : .rename, request, expecting: .status)
        committed = true
    }

    private func openFile(_ path: String, flags: UInt32, permissions: UInt32? = nil) throws -> Data {
        var request = pathRequest(path)
        request.number(flags)
        request.number(UInt32(permissions == nil ? 0 : 4))
        if let permissions { request.number(permissions) }
        var packet = try response(.open, request, expecting: .handle)
        return try packet.readBytes()
    }

    private func withHandle<T>(_ handle: Data, _ action: () throws -> T) throws -> T {
        let result: T
        do {
            result = try action()
        } catch {
            _ = try? response(.close, handleRequest(handle), expecting: .status)
            throw error
        }
        _ = try response(.close, handleRequest(handle), expecting: .status)
        return result
    }

    private func pathRequest(_ path: String) -> Packet {
        var request = Packet()
        request.string(path)
        return request
    }

    private func handleRequest(_ handle: Data) -> Packet {
        var request = Packet()
        request.bytes(handle)
        return request
    }

    private func response(_ type: PacketType, _ payload: Packet, expecting expected: PacketType) throws -> Packet {
        nextID &+= 1
        var request = Packet()
        request.byte(type.rawValue)
        request.number(nextID)
        request.data.append(payload.data)
        try send(request)
        var reply = try receive()
        let actual = try reply.readNumber(UInt8.self)
        guard try reply.readNumber(UInt32.self) == nextID else { throw malformed() }
        if actual == PacketType.status.rawValue {
            let status = try reply.readNumber(UInt32.self)
            let message = String(decoding: try reply.readBytes(), as: UTF8.self)
            guard status == 0 else { throw SFTPStatus(code: status, message: message) }
        }
        guard actual == expected.rawValue else { throw malformed() }
        return reply
    }

    private func send(_ packet: Packet) throws {
        var frame = Packet()
        frame.bytes(packet.data)
        try input.write(contentsOf: frame.data)
    }

    private func receive() throws -> Packet {
        var header = Packet(try readExactly(4))
        let size = try header.readNumber(UInt32.self)
        guard size > 0, size <= 1_048_576 else { throw malformed() }
        return Packet(try readExactly(Int(size)))
    }

    private func readExactly(_ count: Int) throws -> Data {
        var buffer = Data()
        while buffer.count < count {
            guard let bytes = try output.read(upToCount: count - buffer.count), !bytes.isEmpty else {
                throw AppError.message(diagnostics?.text ?? L10n.text("The SFTP connection has closed."))
            }
            buffer.append(bytes)
        }
        return buffer
    }
}

final class Diagnostics {
    private let lock = NSLock()
    private var data = Data()

    func append(_ bytes: Data) {
        lock.lock()
        defer { lock.unlock() }
        data.append(bytes)
        if data.count > 8_192 { data.removeFirst(data.count - 8_192) }
    }

    var text: String? {
        lock.lock()
        defer { lock.unlock() }
        let value = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

func startSFTP(session: SSHSession) throws -> SFTPClient {
    let launch = try session.prepare()
    let process = Process()
    let input = Pipe()
    let output = Pipe()
    let errors = Pipe()
    let diagnostics = Diagnostics()
    errors.fileHandleForReading.readabilityHandler = { pipe in
        let data = pipe.availableData
        if data.isEmpty { pipe.readabilityHandler = nil } else { diagnostics.append(data) }
    }
    process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
    process.arguments = ["-T", "-s", "-o", "ClearAllForwardings=yes", "-o", "RemoteCommand=none"]
        + launch.arguments + ["--", session.host.address, "sftp"]
    process.environment = launch.environment
    process.standardInput = input
    process.standardOutput = output
    process.standardError = errors
    try session.run(process)
    return try SFTPClient(input: input.fileHandleForWriting, output: output.fileHandleForReading, diagnostics: diagnostics)
}
