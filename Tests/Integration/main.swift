import AppKit
import Darwin

signal(SIGPIPE, SIG_IGN)
let environment = ProcessInfo.processInfo.environment
if environment["ITERMINAL_AUTH_SOCKET"] != nil {
    exit(PromptBroker.runHelper(environment: environment, arguments: CommandLine.arguments))
}

func expect(_ condition: Bool, _ message: String) throws {
    guard condition else { throw AppError.message(message) }
}

func exerciseLinuxRecognition() throws {
    let identities: [(String, LinuxDistribution)] = [
        ("openEuler", .openEuler), ("kylin", .kylin), ("ubuntu", .ubuntu), ("centos", .centos),
        ("ol", .oracle), ("debian", .debian), ("uos", .uos), ("rocky", .rocky), ("rhel", .rhel),
        ("arch", .arch), ("opensuse-tumbleweed", .openSUSE), ("almalinux", .alma)
    ]
    for (identifier, system) in identities {
        try expect(LinuxDistribution(osRelease: "ID=\"\(identifier)\"\nID_LIKE=\"rhel debian\"\n") == system,
                   "Unrecognized Linux distribution: \(identifier)")
    }
    try expect(LinuxDistribution(osRelease: "ID=ubuntu\nNAME=\"银河麒麟桌面操作系统\"") == .kylin
               && LinuxDistribution(osRelease: "ID=debian\nPRETTY_NAME=\"UnionTech OS Desktop 20\"") == .uos,
               "Vendor name should distinguish branded derivatives.")
    try expect(LinuxDistribution(osRelease: "ID=ubuntu\nNAME=\"Ubuntu Kylin\"") == .ubuntu
               && LinuxDistribution(osRelease: "ID=unknown\nID_LIKE=\"rhel debian\"") == nil
               && LinuxDistribution.hint(in: "archived-node.example") == nil
               && LinuxDistribution.hint(in: "prod-rocky-01") == .rocky, "Linux name hints were too broad.")
    var welcome = LinuxWelcomeDetector()
    try expect(welcome.feed(Array("\u{001B}[32mWelcome to Ubu".utf8)[...]) == nil
               && welcome.feed(Array("ntu 24.04 LTS\u{001B}[0m\r\n".utf8)[...]) == .ubuntu
               && welcome.remaining == 0, "SSH welcome detection failed across chunk boundaries.")
    var quiet = LinuxWelcomeDetector()
    try expect(quiet.feed(Array(repeating: 65, count: 8_192)[...]) == nil && quiet.remaining == 0,
               "Unrecognized SSH output should stop being buffered.")

    let host = try JSONDecoder().decode(Host.self, from: Data("""
        {"id":"\(UUID())","name":"prod-ubuntu","address":"example.test","user":"","authentication":"本机 SSH 设置"}
        """.utf8))
    defer { host.forgetDistribution() }
    try expect(host.linuxDistribution == nil && host.displayDistribution == .ubuntu, "Old host records must still load.")
    host.rememberDistribution(.debian, fromOSRelease: true)
    host.rememberDistribution(.rocky, fromOSRelease: false)
    try expect(host.displayDistribution == .debian, "A login banner overwrote a verified system.")
    var edited = host
    edited.linuxDistribution = .openEuler
    try expect(edited.displayDistribution == .openEuler, "The manual system icon did not take precedence.")
    edited.linuxDistribution = nil
    edited.address = "new.example.test"
    try expect(edited.detectedDistribution == nil, "A detected system leaked across a host address change.")
}

func exerciseHostTags() throws {
    let legacy = try JSONDecoder().decode(Host.self, from: Data("""
        {"id":"\(UUID())","name":"Legacy","address":"legacy.test","user":"","authentication":"本机 SSH 设置"}
        """.utf8))
    try expect(legacy.tags == nil, "Host records without tags must still load.")

    let tags = [HostTag(name: "Prod", icon: .server), HostTag(name: "数据库", icon: .database), HostTag(name: "North America")]
    var host = Host(address: "tagged.test", tags: ["Prod"])
    try expect(host.displayTags == [HostTag(name: "Prod")], "Existing tag names must use the default icon.")
    host.setTags(tags + [HostTag(name: "PROD", icon: .lock)])
    let restored = try JSONDecoder().decode(Host.self, from: JSONEncoder().encode(host))
    try expect(restored.id == host.id && restored.displayTags == tags, "Saved host tags and icons must round trip without duplicates.")
    var hosts = [restored, Host(address: "other.test", tags: ["prod", "Backup"])]
    HostTag.applyIcons(from: tags, to: &hosts)
    try expect(hosts[1].displayTags == [HostTag(name: "prod", icon: .server), HostTag(name: "Backup")],
               "A tag icon must be shared by hosts with the same tag name.")
    host.setTags([tags[2]])
    try expect(host.tagIcons == nil, "Removed tags must discard their saved icons.")
    host.setTags([])
    try expect(host.tags == nil && host.displayTags.isEmpty, "Removing every tag must clear the saved tags.")
}

func exerciseJumpHosts(_ broker: PromptBroker, fixture: URL, credentialID: UUID) throws {
    let config = fixture.appendingPathComponent("ssh_config")
    let first = Host(address: "loopback", authentication: .localKey,
                     identityPath: fixture.appendingPathComponent("jump key's file").path)
    let middle = Host(address: "middle", authentication: .importedKey, secretID: credentialID, jumpHostID: first.id)
    let target = Host(address: "routed", authentication: .importedKey, secretID: credentialID, jumpHostID: middle.id)
    let restored = try JSONDecoder().decode(Host.self, from: JSONEncoder().encode(target))
    let route = try restored.jumpHosts(in: [first, middle, target])
    try expect(route.map(\.id) == [middle.id, first.id], "Saved jump hosts did not resolve in order.")
    try expect((try? target.jumpHosts(in: [middle])) == nil, "A missing jump host should fail validation.")
    var cyclic = first
    cyclic.jumpHostID = target.id
    try expect((try? target.jumpHosts(in: [cyclic, middle, target])) == nil, "A circular jump route should fail validation.")

    func routedSession() -> SSHSession {
        var jump: SSHSession?
        for hop in route.reversed() {
            jump = SSHSession(host: hop, broker: broker, configFile: config, jump: jump)
        }
        return SSHSession(host: target, broker: broker, configFile: config, jump: jump)
    }

    let shell = routedSession()
    defer { DispatchQueue.main.sync { shell.stop() } }
    let launch = try shell.prepare()
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
    process.arguments = ["-T"] + launch.arguments + ["--", target.address, "printf jump-ok"]
    process.environment = launch.environment
    process.standardOutput = output
    try shell.run(process)
    let response = try output.fileHandleForReading.readToEnd()
    process.waitUntilExit()
    try expect(process.terminationStatus == 0 && response == Data("jump-ok".utf8), "SSH through saved jump hosts failed.")

    let files = routedSession()
    defer { DispatchQueue.main.sync { files.stop() } }
    let client = try startSFTP(session: files)
    _ = try client.directory(fixture.appendingPathComponent("remote").path)
}

func exercise(_ broker: PromptBroker) throws {
    try exerciseLinuxRecognition()
    try exerciseHostTags()
    let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
    let configuration = fixture.appendingPathComponent("ssh_config")
    let credentialID = UUID()
    let key = try Data(contentsOf: fixture.appendingPathComponent("client_key"))
    let credential = Credential(password: "loopback-password", privateKey: key, passphrase: "loopback-passphrase")
    try Keychain.save(credential, id: credentialID)
    defer { try? Keychain.delete(credentialID) }
    let stored = try Keychain.read(credentialID)
    try expect(stored?.privateKey == key && stored?.password == credential.password
               && stored?.passphrase == credential.passphrase, "Keychain round trip failed.")
    try exerciseJumpHosts(broker, fixture: fixture, credentialID: credentialID)

    let quick = try Host.quickConnect("ssh://demo@[::1]:2222")
    try expect(quick.address == "::1" && quick.user == "demo" && quick.port == 2222, "Quick connect failed.")

    let promptSession = SSHSession(host: Host(address: "loopback", secretID: credentialID),
                                   broker: broker, configFile: configuration)
    let promptLaunch = try promptSession.prepare()
    let helper = Process()
    let answer = Pipe()
    helper.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    helper.arguments = ["\(NSUserName())@127.0.0.1's password: "]
    helper.environment = promptLaunch.environment
    helper.standardOutput = answer
    try promptSession.run(helper)
    let returned = try answer.fileHandleForReading.readToEnd()
    helper.waitUntilExit()
    DispatchQueue.main.sync { promptSession.stop() }
    try expect(helper.terminationStatus == 0 && returned == Data("loopback-password\n".utf8),
               "Saved password did not reach the OpenSSH helper.")

    let certificateID = UUID()
    var certifiedKey = credential
    certifiedKey.publicKey = try String(contentsOf: fixture.appendingPathComponent("client_key.pub"), encoding: .utf8)
    certifiedKey.certificate = try String(contentsOf: fixture.appendingPathComponent("client_key-cert.pub"), encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    try Keychain.save(certifiedKey, id: certificateID)
    defer { try? Keychain.delete(certificateID) }
    let certified = SSHSession(host: Host(address: "loopback", authentication: .importedKey, secretID: certificateID),
                               broker: broker, configFile: configuration)
    defer { DispatchQueue.main.sync { certified.stop() } }
    let certificateLaunch = try certified.prepare()
    let certificateSSH = Process()
    let certificateLog = Pipe()
    certificateSSH.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
    certificateSSH.arguments = ["-v", "-T"] + certificateLaunch.arguments + ["--", "loopback", "exit 0"]
    certificateSSH.environment = certificateLaunch.environment
    certificateSSH.standardError = certificateLog
    try certified.run(certificateSSH)
    let certificateDiagnostics = String(decoding: try certificateLog.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
    certificateSSH.waitUntilExit()
    try expect(certificateSSH.terminationStatus == 0 && certificateDiagnostics.split(separator: "\n").contains {
        $0.contains("Server accepts key:") && $0.contains("ED25519-CERT")
    }, "OpenSSH did not authenticate with the imported user certificate.")

    let unsavedID = UUID()
    try Keychain.save(Credential(privateKey: key), id: unsavedID)
    defer { try? Keychain.delete(unsavedID) }
    let unsavedHost = Host(address: "loopback", authentication: .importedKey, secretID: unsavedID)
    let normalPrompt = DispatchQueue.main.sync { broker.unattendedPrompt }
    var requests = 0
    var savedBeforeSuccess = false
    DispatchQueue.main.sync {
        broker.unattendedSavePassphrase = true
        broker.unattendedPrompt = { text in
            if text.hasPrefix("Enter passphrase for ") || text.hasPrefix("Bad passphrase, try again for ") {
                requests += 1
                if (try? Keychain.read(unsavedID))?.passphrase != nil { savedBeforeSuccess = true }
                return requests == 1 ? "intentionally-wrong" : "loopback-passphrase"
            }
            return normalPrompt?(text)
        }
    }
    let firstUnlock = SSHSession(host: unsavedHost, broker: broker, configFile: configuration)
    defer { DispatchQueue.main.sync { firstUnlock.stop() } }
    _ = try firstUnlock.prepare()
    let persisted = try Keychain.read(unsavedID)
    let savedTooSoon = DispatchQueue.main.sync { savedBeforeSuccess }
    try expect(persisted?.passphrase == "loopback-passphrase" && persisted?.privateKey == key && !savedTooSoon,
               "Only a successfully verified passphrase should be persisted.")
    let cancelledID = UUID()
    try Keychain.save(Credential(privateKey: key), id: cancelledID)
    defer { try? Keychain.delete(cancelledID) }
    let cancelled = SSHSession(host: Host(address: "loopback", authentication: .importedKey, secretID: cancelledID),
                               broker: broker, configFile: configuration)
    defer { DispatchQueue.main.sync { cancelled.stop() } }
    DispatchQueue.main.sync { broker.unattendedPrompt = { _ in nil } }
    do {
        _ = try cancelled.prepare()
        throw AppError.message("A cancelled unlock must fail.")
    } catch let error as AppError
        where error.localizedDescription == L10n.text("Could not unlock the private key. Check the format and passphrase.") {}
    let cancelledCredential = try Keychain.read(cancelledID)
    try expect(cancelledCredential?.passphrase == nil, "Cancelling must leave the keychain passphrase unset.")
    let secondBroker = try PromptBroker()
    defer { DispatchQueue.main.sync { secondBroker.shutdownListener() } }
    DispatchQueue.main.sync { secondBroker.unattendedPrompt = normalPrompt }
    let nextTab = SSHSession(host: unsavedHost, broker: secondBroker, configFile: configuration)
    defer { DispatchQueue.main.sync { nextTab.stop() } }
    _ = try nextTab.prepare()
    let promptCount = DispatchQueue.main.sync { requests }
    try expect(promptCount == 2, "Failed unlock should retry once and the verified passphrase should be reused.")
    DispatchQueue.main.sync {
        broker.unattendedPrompt = normalPrompt
        broker.unattendedSavePassphrase = false
    }

    let localAgent = Process()
    let agentSocket = fixture.appendingPathComponent("local-agent").path
    localAgent.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-agent")
    localAgent.arguments = ["-D", "-a", agentSocket]
    localAgent.standardOutput = FileHandle.nullDevice
    localAgent.standardError = FileHandle.nullDevice
    try localAgent.run()
    defer { if localAgent.isRunning { localAgent.terminate(); localAgent.waitUntilExit() } }
    for _ in 0..<80 {
        if FileManager.default.fileExists(atPath: agentSocket) { break }
        Thread.sleep(forTimeInterval: 0.025)
    }
    let agentConfig = fixture.appendingPathComponent("agent_config")
    let normalConfig = try String(contentsOf: configuration, encoding: .utf8)
    try (normalConfig + "  IdentityAgent \(agentSocket)\n").write(to: agentConfig, atomically: true, encoding: .utf8)
    let agentHost = Host(address: "loopback", authentication: .localKey,
                         identityPath: fixture.appendingPathComponent("client_key").path)
    var localUnlocks = 0
    DispatchQueue.main.sync {
        broker.unattendedPrompt = { text in
            if text.hasPrefix("Enter passphrase for key '") {
                localUnlocks += 1
                return localUnlocks == 1 ? "loopback-passphrase" : nil
            }
            return normalPrompt?(text)
        }
    }
    for _ in 0..<2 {
        let session = SSHSession(host: agentHost, broker: broker, configFile: agentConfig)
        defer { DispatchQueue.main.sync { session.stop() } }
        let channel = try startSFTP(session: session)
        _ = try channel.directory(fixture.path)
    }
    let localPromptCount = DispatchQueue.main.sync { localUnlocks }
    try expect(localPromptCount == 1, "The second connection should use the local agent without asking again.")
    DispatchQueue.main.sync { broker.unattendedPrompt = normalPrompt }

    let host = Host(address: "loopback", authentication: .importedKey, secretID: credentialID)
    let shell = SSHSession(host: host, broker: broker, configFile: configuration)
    let launch = try shell.prepare()
    let process = Process()
    let shellOutput = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
    process.arguments = ["-T"] + launch.arguments + ["--", host.address, "printf iterminal-shell-ok"]
    process.environment = launch.environment
    process.standardOutput = shellOutput
    try shell.run(process)
    let commandOutput = try shellOutput.fileHandleForReading.readToEnd()
    process.waitUntilExit()
    DispatchQueue.main.sync { shell.stop() }
    try expect(process.terminationStatus == 0 && commandOutput == Data("iterminal-shell-ok".utf8),
               "SSH with an encrypted imported key failed.")

    let files = SSHSession(host: host, broker: broker, configFile: configuration)
    defer { DispatchQueue.main.sync { files.stop() } }
    let client = try startSFTP(session: files)
    let osRelease = fixture.appendingPathComponent("os-release")
    try Data("ID=opensuse-leap\n".utf8).write(to: osRelease)
    try expect(client.linuxDistribution(releasePaths: [fixture.appendingPathComponent("missing-release").path,
                                                       osRelease.path]) == .openSUSE,
               "SFTP did not read system metadata from the fallback path.")
    try Data(repeating: 65, count: 16_385).write(to: osRelease)
    try expect(client.linuxDistribution(releasePaths: [osRelease.path]) == nil,
               "SFTP should skip oversized operating system metadata.")
    let remote = fixture.appendingPathComponent("remote")
    let initial = try client.directory(remote.path)
    try expect(initial.1.isEmpty, "Remote fixture directory was not empty.")
    let name = "测试 文件.bin"
    let target = remote.appendingPathComponent(name).path
    let source = fixture.appendingPathComponent("upload")
    let payload = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0) })
    try payload.write(to: source)
    try client.upload(source, to: target, replace: false) { _, _ in }
    let listing = try client.directory(remote.path)
    try expect(listing.1.map(\.name) == [name], "SFTP list did not round-trip a Unicode filename.")

    let destination = fixture.appendingPathComponent("download")
    try client.download(target, to: destination, replace: false) { _, _ in }
    let received = try Data(contentsOf: destination)
    try expect(received == payload, "SFTP download bytes differed.")
    do {
        try client.download(target, to: destination, replace: false) { _, _ in }
        throw AppError.message("Existing download should require overwrite permission.")
    } catch let error as AppError {
        try expect(error.localizedDescription == L10n.format("Could not save download: %@", String(cString: strerror(EEXIST))),
                   "Unexpected overwrite failure.")
    }
    let replacement = Data("replacement".utf8)
    try replacement.write(to: source)
    try client.upload(source, to: target, replace: true) { _, _ in }
    try client.download(target, to: destination, replace: true) { _, _ in }
    let replaced = try Data(contentsOf: destination)
    try expect(replaced == replacement, "SFTP overwrite did not commit.")

    do {
        try client.upload(source, to: remote.appendingPathComponent("cancelled").path, replace: false) { sent, _ in
            if sent > 0 { throw CancellationError() }
        }
        throw AppError.message("SFTP should have cancelled the upload.")
    } catch is CancellationError {}
    let afterCancel = try client.directory(remote.path)
    try expect(afterCancel.1.map(\.name) == [name], "Cancelled upload left a partial remote file.")

    let sourceTree = fixture.appendingPathComponent("tree")
    let nested = sourceTree.appendingPathComponent("子目录")
    try FileManager.default.createDirectory(at: nested.appendingPathComponent("empty"), withIntermediateDirectories: true)
    try payload.write(to: nested.appendingPathComponent("with spaces.bin"))
    let remoteTree = remote.appendingPathComponent("tree").path
    try client.uploadDirectory(sourceTree, to: remoteTree) { _, _ in }
    let downloadedTree = fixture.appendingPathComponent("downloaded-tree")
    try client.downloadDirectory(remoteTree, to: downloadedTree) { _, _ in }
    let fromTree = try Data(contentsOf: downloadedTree.appendingPathComponent("子目录/with spaces.bin"))
    try expect(fromTree == payload && FileManager.default.fileExists(
        atPath: downloadedTree.appendingPathComponent("子目录/empty").path), "Directory copy lost a file or empty folder.")
    let cancelledTree = remote.appendingPathComponent("cancelled-tree").path
    do {
        try client.uploadDirectory(sourceTree, to: cancelledTree) { amount, _ in
            if amount > 0 { throw CancellationError() }
        }
        throw AppError.message("Directory transfer should have been cancelled.")
    } catch is CancellationError {}
    let treeListing = try client.directory(remote.path)
    try expect(!treeListing.1.contains { $0.name == "cancelled-tree" || $0.name.hasPrefix(".iterminal-") },
               "A cancelled directory transfer left a partial directory.")
    let cancelledDownload = fixture.appendingPathComponent("cancelled-download")
    do {
        try client.downloadDirectory(remoteTree, to: cancelledDownload) { amount, _ in
            if amount > 0 { throw CancellationError() }
        }
        throw AppError.message("Directory download should have been cancelled.")
    } catch is CancellationError {}
    try expect(!FileManager.default.fileExists(atPath: cancelledDownload.path), "Cancellation committed a partial download.")

    let peerSession = SSHSession(host: host, broker: broker, configFile: configuration)
    defer { DispatchQueue.main.sync { peerSession.stop() } }
    let peer = try startSFTP(session: peerSession)
    let peerFolder = fixture.appendingPathComponent("peer").path
    try peer.makeDirectory(peerFolder)
    try client.copy(remoteTree, directory: true, to: peerFolder + "/copied", on: peer) { _, _ in }
    let copied = fixture.appendingPathComponent("peer/copy-check")
    try peer.rename(peerFolder + "/copied/子目录/with spaces.bin", to: peerFolder + "/renamed")
    try peer.download(peerFolder + "/renamed", to: copied, replace: false) { _, _ in }
    let peerBytes = try Data(contentsOf: copied)
    try expect(peerBytes == payload, "Cross-session copy or rename changed file contents.")
    try peer.remove(peerFolder + "/renamed", directory: false)
    try peer.remove(peerFolder + "/copied/子目录/empty", directory: true)
    let remains = try peer.directory(peerFolder + "/copied/子目录")
    try expect(remains.1.isEmpty, "Remote remove did not remove the selected entries.")

    let localKey = Host(address: "loopback", authentication: .localKey,
                        identityPath: fixture.appendingPathComponent("client_key").path, secretID: credentialID)
    let fresh = SSHSession(host: localKey, broker: broker, configFile: fixture.appendingPathComponent("fresh_config"))
    defer { DispatchQueue.main.sync { fresh.stop() } }
    let trusted = try startSFTP(session: fresh)
    let freshListing = try trusted.directory(remote.path)
    try expect(Set(freshListing.1.map(\.name)) == Set([name, "tree"]), "Initial host trust or local identity file failed.")

    let mismatch = SSHSession(host: host, broker: broker, configFile: fixture.appendingPathComponent("mismatch_config"))
    defer { DispatchQueue.main.sync { mismatch.stop() } }
    let mismatchLaunch = try mismatch.prepare()
    let rejected = Process()
    let errors = Pipe()
    rejected.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
    rejected.arguments = ["-T"] + mismatchLaunch.arguments + ["--", host.address, "exit 0"]
    rejected.environment = mismatchLaunch.environment
    rejected.standardError = errors
    try mismatch.run(rejected)
    let diagnostic = try errors.fileHandleForReading.readToEnd() ?? Data()
    rejected.waitUntilExit()
    try expect(rejected.terminationStatus != 0 &&
               String(decoding: diagnostic, as: UTF8.self).contains("REMOTE HOST IDENTIFICATION HAS CHANGED"),
               "A changed host key was not rejected.")
}

do {
    let broker = try PromptBroker()
    broker.unattendedPrompt = { text in
        if text.contains("Are you sure you want to continue connecting"), text.contains("key fingerprint is") {
            return "yes"
        }
        fputs("Unexpected interactive prompt: \(text)\n", stderr)
        return nil
    }
    DispatchQueue.global(qos: .userInitiated).async {
        do {
            try exercise(broker)
            DispatchQueue.main.sync { broker.shutdownListener() }
            print("PASS: verified key passphrase saved only after success, reusable key passphrase, Keychain, saved-password helper, local and imported SSH keys, user certificate, jump host SSH and SFTP, SFTP files and directories, cross-host relay, rename, mkdir, remove, overwrite, cancel, first trust and changed host key.")
            exit(0)
        } catch {
            DispatchQueue.main.sync { broker.shutdownListener() }
            fputs("FAIL: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
    RunLoop.main.run()
} catch {
    fputs("FAIL: \(error.localizedDescription)\n", stderr)
    exit(1)
}
