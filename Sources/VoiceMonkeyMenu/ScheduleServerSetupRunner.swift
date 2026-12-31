import Foundation
import VoiceMonkeyCore

enum ScheduleServerSetupEvent: Equatable {
    case status(String)
    case needsLogin
    case finished(url: String)
    case failed(String)
}

@MainActor
final class ScheduleServerSetupRunner: ObservableObject {
    @Published private(set) var status = "Enter and confirm a secret to set up the schedule server."
    @Published private(set) var progress: [String] = []
    @Published private(set) var needsLogin = false
    @Published private(set) var isRunning = false
    @Published private(set) var finishedURL: String?
    @Published private(set) var errorMessage: String?

    private var process: Process?
    private var loginProcess: Process?
    private var outputCollector: SetupOutputCollector?

    func start(secret: String, token: String) {
        guard !isRunning else { return }
        errorMessage = nil
        finishedURL = nil
        needsLogin = false
        progress = ["Setting up Schedule server..."]
        status = "Setting up Schedule server..."
        isRunning = true
        Task {
            await runSetup(secret: secret, token: token)
        }
    }

    func continueAfterLogin(secret: String, token: String) {
        needsLogin = false
        start(secret: secret, token: token)
    }

    func cancel() {
        process?.terminate()
        loginProcess?.terminate()
        process = nil
        loginProcess = nil
        outputCollector = nil
        isRunning = false
    }

    private func noteProgress(_ line: String) {
        guard let message = ScheduleServerSetup.progressMessage(from: line) else { return }
        if progress.last != message {
            progress.append(message)
        }
        status = message
    }

    private func runSetup(secret: String, token: String) async {
        do {
            let workspace = try prepareWorkspace()
            let output = try await runScript(
                workspace: workspace,
                secret: secret,
                token: token
            )
            if output.needsLogin {
                try startCloudflareLogin(workspace: workspace)
                needsLogin = true
                isRunning = false
                status = "Finish signing in to Cloudflare in the browser, then continue."
                return
            }
            if let url = output.url {
                finishedURL = url
                status = "Schedule server created!"
                isRunning = false
                return
            }
            throw SetupError(output.error ?? "Could not set up the schedule server")
        } catch {
            errorMessage = (error as? SetupError)?.message ?? error.localizedDescription
            status = errorMessage ?? "Could not set up the schedule server"
            isRunning = false
        }
    }

    private func prepareWorkspace() throws -> SetupWorkspace {
        let fileManager = FileManager.default
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("VM Alexa", isDirectory: true)
        let scheduler = support.appendingPathComponent("scheduler", isDirectory: true)
        try fileManager.createDirectory(at: scheduler, withIntermediateDirectories: true)

        guard let source = schedulerSource() else {
            throw SetupError("Could not find the scheduler files")
        }
        try copyScheduler(from: source, to: scheduler)

        guard let script = setupScript() else {
            throw SetupError("Could not find setup-schedule-server.sh")
        }
        let installedScript = support.appendingPathComponent("setup-schedule-server.sh")
        if fileManager.fileExists(atPath: installedScript.path) {
            try fileManager.removeItem(at: installedScript)
        }
        try fileManager.copyItem(at: script, to: installedScript)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installedScript.path)
        return SetupWorkspace(root: support, scheduler: scheduler, script: installedScript)
    }

    private func schedulerSource() -> URL? {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("scheduler", isDirectory: true)
        if let bundled, hasSchedulerConfig(in: bundled) {
            return bundled
        }
        let repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("scheduler")
        if hasSchedulerConfig(in: repo) {
            return repo
        }
        return nil
    }

    private func hasSchedulerConfig(in directory: URL) -> Bool {
        let fileManager = FileManager.default
        return fileManager.fileExists(atPath: directory.appendingPathComponent("wrangler.jsonc").path)
            || fileManager.fileExists(atPath: directory.appendingPathComponent("wrangler.jsonc.example").path)
    }

    private func setupScript() -> URL? {
        if let bundled = Bundle.main.url(forResource: "setup-schedule-server", withExtension: "sh") {
            return bundled
        }
        let repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("setup-schedule-server.sh")
        if FileManager.default.fileExists(atPath: repo.path) {
            return repo
        }
        return nil
    }

    private func copyScheduler(from source: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        let items = try fileManager.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
        for item in items {
            let name = item.lastPathComponent
            if name == "node_modules" || name == ".wrangler" || name == ".dev.vars" {
                continue
            }
            let target = destination.appendingPathComponent(name)
            if fileManager.fileExists(atPath: target.path) {
                if name == "wrangler.jsonc" {
                    continue
                }
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: item, to: target)
        }
        try ensureLocalWranglerConfig(in: destination)
    }

    private func ensureLocalWranglerConfig(in directory: URL) throws {
        let fileManager = FileManager.default
        let config = directory.appendingPathComponent("wrangler.jsonc")
        let example = directory.appendingPathComponent("wrangler.jsonc.example")
        let existing = fileManager.fileExists(atPath: config.path)
            ? try String(contentsOf: config, encoding: .utf8)
            : nil
        guard fileManager.fileExists(atPath: example.path) else {
            if existing == nil {
                throw SetupError("Could not find wrangler.jsonc.example")
            }
            return
        }
        let next = ScheduleServerSetup.localWranglerConfig(
            existing: existing,
            example: try String(contentsOf: example, encoding: .utf8)
        )
        if existing != next {
            try next.write(to: config, atomically: true, encoding: .utf8)
        }
    }

    private func runScript(workspace: SetupWorkspace, secret: String, token: String) async throws -> ScriptResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [workspace.script.path]
            process.currentDirectoryURL = workspace.root
            var environment = ProcessInfo.processInfo.environment
            environment["VM_ALEXA_SCHEDULER_DIR"] = workspace.scheduler.path
            environment["VM_ALEXA_SCHEDULE_SECRET"] = secret
            environment["VM_ALEXA_VOICEMONKEY_TOKEN"] = token
            environment["VM_ALEXA_NONINTERACTIVE"] = "1"
            environment["PATH"] = Self.searchPath()
            process.environment = environment

            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr
            self.process = process

            let collector = SetupOutputCollector()
            self.outputCollector = collector
            stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                let lines = collector.appendStdout(data)
                Task { @MainActor in
                    for line in lines {
                        self?.noteProgress(line)
                    }
                }
            }
            stderr.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                collector.appendStderr(data)
            }

            process.terminationHandler = { [weak self] finished in
                stdout.fileHandleForReading.readabilityHandler = nil
                stderr.fileHandleForReading.readabilityHandler = nil
                let leftoverOut = stdout.fileHandleForReading.readDataToEndOfFile()
                let leftoverErr = stderr.fileHandleForReading.readDataToEndOfFile()
                let lines = collector.appendStdout(leftoverOut) + collector.finishStdout()
                collector.appendStderr(leftoverErr)
                let combined = collector.combinedOutput()
                Task { @MainActor in
                    for line in lines {
                        self?.noteProgress(line)
                    }
                    self?.process = nil
                    self?.outputCollector = nil
                    if finished.terminationStatus == 10 || combined.contains("NEED_LOGIN") {
                        continuation.resume(returning: ScriptResult(needsLogin: true, url: nil, error: nil))
                        return
                    }
                    if finished.terminationStatus == 0, let url = ScheduleServerSetup.workerURL(fromDeployOutput: combined) {
                        continuation.resume(returning: ScriptResult(needsLogin: false, url: url, error: nil))
                        return
                    }
                    let message = combined
                        .split(separator: "\n")
                        .map(String.init)
                        .last(where: { !$0.hasPrefix("WORKER_URL=") && $0 != "NEED_LOGIN" })
                        ?? "Could not set up the schedule server"
                    continuation.resume(returning: ScriptResult(needsLogin: false, url: nil, error: message))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: SetupError("Could not start schedule server setup"))
            }
        }
    }

    private func startCloudflareLogin(workspace: SetupWorkspace) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["npx", "wrangler", "login"]
        process.currentDirectoryURL = workspace.scheduler
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = Self.searchPath()
        process.environment = environment
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        loginProcess = process
    }

    static func searchPath() -> String {
        var parts: [String] = []
        let home = FileManager.default.homeDirectoryForCurrentUser
        let nvm = home.appendingPathComponent(".nvm/versions/node")
        if let versions = try? FileManager.default.contentsOfDirectory(at: nvm, includingPropertiesForKeys: nil) {
            let latest = versions
                .filter { $0.lastPathComponent.hasPrefix("v") }
                .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }
                .last
            if let latest {
                parts.append(latest.appendingPathComponent("bin").path)
            }
        }
        parts.append(contentsOf: [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin",
        ])
        if let existing = ProcessInfo.processInfo.environment["PATH"], !existing.isEmpty {
            parts.append(existing)
        }
        return parts.joined(separator: ":")
    }
}

private struct SetupWorkspace {
    var root: URL
    var scheduler: URL
    var script: URL
}

private struct ScriptResult {
    var needsLogin: Bool
    var url: String?
    var error: String?
}

private struct SetupError: Error {
    var message: String
    init(_ message: String) { self.message = message }
}

private final class SetupOutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var stdout = Data()
    private var stderr = Data()
    private var pending = ""

    func appendStdout(_ data: Data) -> [String] {
        guard !data.isEmpty else { return [] }
        lock.lock()
        defer { lock.unlock() }
        stdout.append(data)
        pending += String(data: data, encoding: .utf8) ?? ""
        var lines: [String] = []
        while let range = pending.range(of: "\n") {
            let line = String(pending[..<range.lowerBound])
            pending.removeSubrange(..<range.upperBound)
            lines.append(line)
        }
        return lines
    }

    func appendStderr(_ data: Data) {
        guard !data.isEmpty else { return }
        lock.lock()
        stderr.append(data)
        lock.unlock()
    }

    func combinedOutput() -> String {
        lock.lock()
        defer { lock.unlock() }
        let out = String(data: stdout, encoding: .utf8) ?? ""
        let err = String(data: stderr, encoding: .utf8) ?? ""
        return [out, err].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func finishStdout() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        guard !pending.isEmpty else { return [] }
        let line = pending
        pending = ""
        return [line]
    }
}
