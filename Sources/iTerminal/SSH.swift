import AppKit
import Darwin
import Foundation

private func systemFailure(_ action: String) -> AppError {
    .message(L10n.format("%@: %@", action, String(cString: strerror(errno))))
}

private func sshTempDirectory() throws -> String {
    var template = Array("/tmp/iterminal.XXXXXX".utf8CString)
    guard let path = mkdtemp(&template) else { throw systemFailure(L10n.text("Could not create session directory")) }
    return String(cString: path)
}

private func unixSocket() throws -> Int32 {
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { throw systemFailure(L10n.text("Could not create authentication socket")) }
    _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
    var enabled: Int32 = 1
    setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
    return descriptor
}

private func withUnixAddress<T>(_ path: String, _ action: (UnsafePointer<sockaddr>, socklen_t) -> T) throws -> T {
    let bytes = path.utf8CString
    var address = sockaddr_un()
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
        throw AppError.message(L10n.text("The authentication socket path is too long."))
    }
    address.sun_family = sa_family_t(AF_UNIX)
    address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    let length = socklen_t(address.sun_len)
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
    return withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { action($0, length) }
    }
}

private struct Prompt: Codable {
    let token: UUID
    let text: String
    let hint: String
    let importedKey: Bool
}

// Accessed on the main queue by every window's prompt broker.
private enum UnlockedKeyPassphrases {
    static var values: [UUID: String] = [:]
}

final class PromptBroker {
    private struct Registration {
        let host: Host
        let account: String?
        let hostname: String?
        let credential: Credential?
        var sentPassword = false
        var sentPassphrase = false
        var pendingUnlock: String?
        var saveAfterUnlock = false
    }

    private let folder: String
    private let listener: Int32
    private let source: DispatchSourceRead
    private var registrations = [UUID: Registration]()
    private var pending = [(Prompt, FileHandle)]()
    private var presenting = false
    var window: NSWindow?
    var unattendedPrompt: ((String) -> String?)?
    var unattendedSavePassphrase = false
    var path: String { folder + "/auth" }

    init() throws {
        let folder = try sshTempDirectory()
        let descriptor: Int32
        do {
            descriptor = try unixSocket()
        } catch {
            try? FileManager.default.removeItem(atPath: folder)
            throw error
        }
        do {
            guard try withUnixAddress(folder + "/auth", { bind(descriptor, $0, $1) }) == 0,
                  listen(descriptor, 8) == 0 else { throw systemFailure(L10n.text("Could not listen for authentication requests")) }
        } catch {
            close(descriptor)
            try? FileManager.default.removeItem(atPath: folder)
            throw error
        }
        self.folder = folder
        listener = descriptor
        source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: .global(qos: .userInitiated))
        source.setEventHandler { [weak self] in self?.acceptPrompt() }
        source.setCancelHandler { close(descriptor) }
        source.resume()
    }

    deinit {
        shutdownListener()
    }

    func shutdownListener() {
        source.cancel()
        try? FileManager.default.removeItem(atPath: folder)
    }

    func register(_ token: UUID, host: Host, account: String?, hostname: String?, credential: Credential?) {
        registrations[token] = Registration(host: host, account: account, hostname: hostname, credential: credential)
    }

    func unregister(_ token: UUID) { registrations.removeValue(forKey: token) }

    private func acceptPrompt() {
        let descriptor = accept(listener, nil, nil)
        guard descriptor >= 0 else { return }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        var enabled: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var user: uid_t = 0
        var group: gid_t = 0
        guard getpeereid(descriptor, &user, &group) == 0, user == getuid() else {
            close(descriptor)
            return
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                var data = Data()
                while let chunk = try handle.read(upToCount: 4_096), !chunk.isEmpty {
                    data.append(chunk)
                    guard data.count <= 32_768 else { return }
                }
                let prompt = try JSONDecoder().decode(Prompt.self, from: data)
                DispatchQueue.main.async {
                    self?.pending.append((prompt, handle))
                    self?.showNext()
                }
            } catch {
                try? handle.close()
            }
        }
    }

    func finishKeyLoad(_ token: UUID, succeeded: Bool) -> (id: UUID, passphrase: String)? {
        guard var registration = registrations[token], let id = registration.host.secretID else { return nil }
        defer {
            registration.pendingUnlock = nil
            registration.saveAfterUnlock = false
            registrations[token] = registration
        }
        guard succeeded, let passphrase = registration.pendingUnlock else { return nil }
        UnlockedKeyPassphrases.values[id] = passphrase
        return registration.saveAfterUnlock ? (id, passphrase) : nil
    }

    static func forgetKey(_ id: UUID) {
        if Thread.isMainThread {
            UnlockedKeyPassphrases.values.removeValue(forKey: id)
        } else {
            DispatchQueue.main.async { UnlockedKeyPassphrases.values.removeValue(forKey: id) }
        }
    }

    private func showNext() {
        guard !presenting else { return }
        while !pending.isEmpty {
            let (prompt, handle) = pending.removeFirst()
            guard var registration = registrations[prompt.token] else {
                try? handle.close()
                continue
            }
            let text = prompt.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let isTrust = text.contains("Are you sure you want to continue connecting")
                && text.contains("key fingerprint is")
            let isPassword = registration.account.flatMap { user in
                registration.hostname.map { text == "\(user)@\($0)'s password:" }
            } ?? false
            if !prompt.importedKey, isPassword, !registration.sentPassword,
               let password = registration.credential?.password {
                registration.sentPassword = true
                registrations[prompt.token] = registration
                finish(handle, answer: password)
                continue
            }
            let isPassphrase = text.hasPrefix("Enter passphrase for ")
            let isRetry = prompt.importedKey && registration.sentPassphrase
                && (isPassphrase || text.hasPrefix("Bad passphrase, try again for "))
            let importedID = prompt.importedKey ? registration.host.secretID : nil
            if isRetry, let importedID {
                if registration.pendingUnlock == UnlockedKeyPassphrases.values[importedID] {
                    UnlockedKeyPassphrases.values.removeValue(forKey: importedID)
                }
                registration.pendingUnlock = nil
                registration.saveAfterUnlock = false
                registrations[prompt.token] = registration
            }
            let isSelectedLocalKey = registration.host.authentication == .localKey
                && registration.host.identityPath.map { text == "Enter passphrase for key '\($0)':" } == true
            let temporary = importedID.flatMap { UnlockedKeyPassphrases.values[$0] }
            if isPassphrase, (prompt.importedKey || isSelectedLocalKey), !registration.sentPassphrase,
               let passphrase = temporary ?? registration.credential?.passphrase {
                registration.sentPassphrase = true
                if prompt.importedKey { registration.pendingUnlock = passphrase }
                registrations[prompt.token] = registration
                finish(handle, answer: passphrase)
                continue
            }

            if let unattendedPrompt {
                let answer = unattendedPrompt(text)
                rememberCandidate(answer, for: prompt, isKeyPrompt: isPassphrase || isRetry, save: unattendedSavePassphrase)
                finish(handle, answer: answer)
                continue
            }

            presenting = true
            let alert = NSAlert()
            alert.messageText = isTrust ? L10n.text("Verify Host Key") : L10n.format("SSH Authentication · %@", registration.host.title)
            alert.informativeText = String(text.prefix(4_096))
            let isConfirmation = isTrust || prompt.hint == "confirm"
            let canSave = importedID != nil && (isPassphrase || isRetry)
            let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
            let save = NSButton(checkboxWithTitle: L10n.text("Save to macOS Keychain"), target: nil, action: nil)
            save.state = .off
            if !isConfirmation {
                field.placeholderString = L10n.text("Enter a password, passphrase, or verification code")
                if canSave {
                    let controls = NSStackView(views: [field, save])
                    controls.orientation = .vertical
                    controls.alignment = .leading
                    controls.spacing = 8
                    controls.frame = NSRect(x: 0, y: 0, width: 340, height: 54)
                    field.widthAnchor.constraint(equalToConstant: 340).isActive = true
                    alert.accessoryView = controls
                } else {
                    alert.accessoryView = field
                }
                alert.window.initialFirstResponder = field
            }
            if isConfirmation {
                alert.addButton(withTitle: L10n.text("Cancel"))
                let approve = alert.addButton(withTitle: isTrust ? L10n.text("Trust Host Key") : L10n.text("Confirm"))
                approve.keyEquivalent = ""
            } else {
                alert.addButton(withTitle: L10n.text("Continue"))
                alert.addButton(withTitle: L10n.text("Cancel"))
            }
            let completion: (NSApplication.ModalResponse) -> Void = { [weak self] response in
                guard let self else { return }
                let accepted = response == (isConfirmation ? .alertSecondButtonReturn : .alertFirstButtonReturn)
                let active = self.registrations[prompt.token] != nil
                let answer = accepted && active ? (isConfirmation ? "yes" : field.stringValue) : nil
                self.rememberCandidate(answer, for: prompt, isKeyPrompt: isPassphrase || isRetry,
                                       save: canSave && save.state == .on)
                self.finish(handle, answer: answer)
                self.presenting = false
                self.showNext()
            }
            if let window {
                alert.beginSheetModal(for: window, completionHandler: completion)
            } else {
                completion(alert.runModal())
            }
            return
        }
    }

    private func rememberCandidate(_ answer: String?, for prompt: Prompt, isKeyPrompt: Bool, save: Bool) {
        guard prompt.importedKey, isKeyPrompt, let answer, !answer.isEmpty,
              var registration = registrations[prompt.token] else { return }
        registration.sentPassphrase = true
        registration.pendingUnlock = answer
        registration.saveAfterUnlock = save
        registrations[prompt.token] = registration
    }

    private func finish(_ handle: FileHandle, answer: String?) {
        if let answer, !answer.contains("\n"), !answer.contains("\r"), !answer.contains("\0") {
            try? handle.write(contentsOf: Data((answer + "\n").utf8))
        }
        try? handle.close()
    }

    static func runHelper(environment: [String: String], arguments: [String]) -> Int32 {
        guard arguments.count == 2,
              let path = environment["ITERMINAL_AUTH_SOCKET"],
              let value = environment["ITERMINAL_AUTH_TOKEN"], let token = UUID(uuidString: value) else { return 1 }
        let prompt = Prompt(token: token, text: arguments[1], hint: environment["SSH_ASKPASS_PROMPT"] ?? "",
                            importedKey: environment["ITERMINAL_KEY_LOAD"] == "1")
        do {
            let descriptor = try unixSocket()
            let socket = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            guard try withUnixAddress(path, { connect(descriptor, $0, $1) }) == 0 else { return 1 }
            try socket.write(contentsOf: JSONEncoder().encode(prompt))
            shutdown(descriptor, SHUT_WR)
            guard let response = try socket.readToEnd(), !response.isEmpty else { return 1 }
            try FileHandle.standardOutput.write(contentsOf: response)
            return 0
        } catch {
            return 1
        }
    }
}

final class SSHSession {
    let token = UUID()
    let host: Host
    private let broker: PromptBroker
    private let configFile: URL?
    private let jump: SSHSession?
    private let lock = NSLock()
    private var cancelled = false
    private var processes = [Process]()
    private var folder: String?

    init(host: Host, broker: PromptBroker, configFile: URL? = nil, jump: SSHSession? = nil) {
        self.host = host
        self.broker = broker
        self.configFile = configFile
        self.jump = jump
    }

    func prepare() throws -> (arguments: [String], environment: [String: String]) {
        try host.validate()
        let proxy = try jump.map { _ in
            try sessionDirectory().appendingPathComponent("proxy")
        }
        var arguments = (configFile.map { ["-F", $0.path] } ?? []) + host.arguments
        if let proxy {
            arguments += ["-o", "ProxyCommand=\(proxy.path)", "-o", "ProxyUseFdpass=no"]
        }
        let config = try effectiveConfig(arguments: arguments)
        if let jump, let proxy {
            guard let hostname = config["hostname"], !hostname.isEmpty,
                  let port = config["port"].flatMap(Int.init), (1...65535).contains(port) else {
                throw AppError.message(L10n.text("OpenSSH could not read this host's configuration."))
            }
            try writeProxy(to: proxy, jump: jump, destination: "[\(hostname)]:\(port)")
        }
        let credential = try Keychain.readForSession(host.secretID)
        // A managed proxy uses a different broker token for each hop.
        let canMatchPassword = proxy != nil || (config["proxyjump"] == nil && config["proxycommand"] == nil)
        try DispatchQueue.main.sync {
            try checkActive()
            broker.register(token, host: host, account: canMatchPassword ? config["user"] : nil,
                            hostname: canMatchPassword ? config["hostname"] : nil, credential: credential)
        }
        var environment = ProcessInfo.processInfo.environment
        environment["SSH_ASKPASS"] = CommandLine.arguments[0]
        environment["SSH_ASKPASS_REQUIRE"] = "force"
        environment["ITERMINAL_AUTH_SOCKET"] = broker.path
        environment["ITERMINAL_AUTH_TOKEN"] = token.uuidString
        environment["TERM"] = "xterm-256color"
        environment["LC_ALL"] = "en_US.UTF-8"
        if host.authentication == .automatic || host.authentication == .localKey,
           config["addkeystoagent"] == "false", config["identityagent"] != "none",
           config["identityagent"] != nil || environment["SSH_AUTH_SOCK"] != nil {
            arguments += ["-o", "AddKeysToAgent=1h"]
        }
        if host.authentication == .importedKey {
            guard let key = credential?.privateKey else { throw AppError.message(L10n.text("Keychain does not contain a private key for this host.")) }
            let publicKey = try startAgent(privateKey: key, environment: environment)
            arguments += ["-a", "-o", "IdentityAgent=\(publicKey.deletingLastPathComponent().path)/agent",
                          "-o", "IdentitiesOnly=yes", "-o", "AddKeysToAgent=no", "-i", publicKey.path]
            if let certificate = credential?.certificate {
                let file = publicKey.deletingLastPathComponent().appendingPathComponent("identity-cert.pub")
                try Data((certificate + "\n").utf8).write(to: file, options: .atomic)
                arguments += ["-o", "CertificateFile=\(file.path)"]
            }
            if let expected = credential?.publicKey {
                let derived = try String(contentsOf: publicKey, encoding: .utf8)
                guard keyMaterial(expected) == keyMaterial(derived) else {
                    throw AppError.message(L10n.text("The public key does not match the private key."))
                }
            }
        }
        try checkActive()
        return (arguments, environment)
    }

    private func keyMaterial(_ key: String) -> [Substring] {
        Array(key.split(whereSeparator: \.isWhitespace).prefix(2))
    }

    private func writeProxy(to file: URL, jump: SSHSession, destination: String) throws {
        let launch = try jump.prepare()
        let arguments = ["/usr/bin/ssh", "-T", "-W", destination,
                         "-o", "RemoteCommand=none", "-o", "ExitOnForwardFailure=yes",
                         "-o", "ClearAllForwardings=yes", "-o", "PermitLocalCommand=no",
                         "-o", "ForwardAgent=no", "-o", "ForwardX11=no"]
            + launch.arguments + ["--", jump.host.address]
        let command = arguments.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            .joined(separator: " ")
        // Only the private script path is expanded by OpenSSH. Credentials stay in the broker and agent.
        let script = "#!/bin/sh\nexport ITERMINAL_AUTH_TOKEN=\(jump.token.uuidString)\nexec \(command)\n"
        try checkActive()
        try Data(script.utf8).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
    }

    private func effectiveConfig(arguments: [String]) throws -> [String: String] {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        process.arguments = ["-G", "-T"] + arguments + ["--", host.address]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try run(process)
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw AppError.message(L10n.text("OpenSSH could not read this host's configuration.")) }
        var values: [String: String] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1)
            if parts.count == 2, ["user", "hostname", "port", "proxyjump", "proxycommand", "identityagent", "addkeystoagent"].contains(parts[0]),
               parts[1] != "none" || parts[0] == "identityagent" {
                values[String(parts[0])] = String(parts[1])
            }
        }
        return values
    }

    private func sessionDirectory() throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { throw CancellationError() }
        let path = try folder ?? sshTempDirectory()
        folder = path
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private func startAgent(privateKey: Data, environment: [String: String]) throws -> URL {
        let directory = try sessionDirectory()
        let socket = directory.appendingPathComponent("agent").path
        let agent = Process()
        agent.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-agent")
        agent.arguments = ["-D", "-a", socket, "-t", "3600"]
        agent.standardOutput = FileHandle.nullDevice
        agent.standardError = FileHandle.nullDevice
        try run(agent)
        let deadline = Date().addingTimeInterval(3)
        while !FileManager.default.fileExists(atPath: socket), agent.isRunning, Date() < deadline {
            try checkActive()
            Thread.sleep(forTimeInterval: 0.02)
        }
        guard agent.isRunning, FileManager.default.fileExists(atPath: socket) else {
            throw AppError.message(L10n.text("Could not start the SSH agent for this session."))
        }

        var agentEnvironment = environment
        agentEnvironment["SSH_AUTH_SOCK"] = socket
        agentEnvironment["ITERMINAL_KEY_LOAD"] = "1"
        let add = Process()
        let input = Pipe()
        add.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-add")
        add.arguments = ["-q", "-k", "-"]
        add.environment = agentEnvironment
        add.standardInput = input
        add.standardOutput = FileHandle.nullDevice
        add.standardError = FileHandle.nullDevice
        try run(add)
        try input.fileHandleForWriting.write(contentsOf: privateKey)
        try input.fileHandleForWriting.close()
        add.waitUntilExit()
        let save = DispatchQueue.main.sync { broker.finishKeyLoad(token, succeeded: add.terminationStatus == 0) }
        if let save {
            do {
                try Keychain.saveVerifiedPassphrase(save.passphrase, for: save.id)
            } catch {
                DispatchQueue.main.async { [weak broker] in
                    let alert = NSAlert()
                    alert.messageText = L10n.text("Private Key Unlocked, Passphrase Not Saved")
                    alert.informativeText = error.localizedDescription
                    if let window = broker?.window { alert.beginSheetModal(for: window) }
                    else { alert.runModal() }
                }
            }
        }
        guard add.terminationStatus == 0 else { throw AppError.message(L10n.text("Could not unlock the private key. Check the format and passphrase.")) }

        let list = Process()
        let output = Pipe()
        list.executableURL = add.executableURL
        list.arguments = ["-L"]
        list.environment = agentEnvironment
        list.standardOutput = output
        list.standardError = FileHandle.nullDevice
        try run(list)
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        list.waitUntilExit()
        guard list.terminationStatus == 0, !data.isEmpty else { throw AppError.message(L10n.text("Could not read the public key for this private key.")) }
        let file = directory.appendingPathComponent("identity.pub")
        try data.write(to: file, options: .atomic)
        return file
    }

    func run(_ process: Process) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { throw CancellationError() }
        processes.removeAll { !$0.isRunning }
        try process.run()
        processes.append(process)
    }

    private func checkActive() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { throw CancellationError() }
    }

    func stop() {
        lock.lock()
        cancelled = true
        let children = processes
        processes.removeAll()
        let directory = folder
        folder = nil
        lock.unlock()
        broker.unregister(token)
        for process in children where process.isRunning { process.terminate() }
        jump?.stop()
        if let directory { try? FileManager.default.removeItem(atPath: directory) }
    }
}
