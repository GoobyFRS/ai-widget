import Foundation

struct Meter: Identifiable, Sendable {
    let label: String
    let percent: Double
    let detail: String
    var id: String { label }
}

struct UsageError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: - Running CLI tools

/// Apps launched from Finder don't inherit the shell PATH, so look in the usual places.
private let binDirectories = [
    NSHomeDirectory() + "/.local/bin",
    "/opt/homebrew/bin",
    "/usr/local/bin",
]

private func run(_ tool: String, _ arguments: [String], timeout: TimeInterval = 45) throws -> Data {
    guard let path = binDirectories.map({ "\($0)/\(tool)" })
        .first(where: FileManager.default.isExecutableFile(atPath:))
    else { throw UsageError(message: "`\(tool)` not found") }

    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.currentDirectoryURL = FileManager.default.temporaryDirectory
    process.environment = ProcessInfo.processInfo.environment.merging(
        ["PATH": (binDirectories + ["/usr/bin", "/bin"]).joined(separator: ":")]
    ) { _, new in new }
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()

    let watchdog = DispatchWorkItem { process.terminate() }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    watchdog.cancel()

    guard process.terminationReason == .exit else {
        throw UsageError(message: "`\(tool)` timed out")
    }
    guard process.terminationStatus == 0 else {
        throw UsageError(message: "`\(tool)` failed. Offline or signed out?")
    }
    return data
}

// MARK: - Claude

/// `/usage` is handled locally by Claude Code, so this consumes no plan usage.
func fetchClaude() throws -> [Meter] {
    struct Response: Decodable { let result: String }
    let data = try run("claude", [
        "-p", "/usage", "--output-format", "json", "--no-session-persistence", "--safe-mode",
    ])
    let meters = parseClaude(try JSONDecoder().decode(Response.self, from: data).result)
    guard !meters.isEmpty else { throw UsageError(message: "No plan limits in `claude` output") }
    return meters
}

/// Parses lines like:
/// `Current session: 7% used · 27m of 5h · resets Dec 18 at 10:40pm (America/Los_Angeles)`
func parseClaude(_ text: String) -> [Meter] {
    text.split(separator: "\n").compactMap { line in
        guard let match = line.wholeMatch(of: /([^:]+): (\d+(?:\.\d+)?)% used(.*)/),
              let percent = Double(match.2)
        else { return nil }
        let reset = match.3.firstMatch(of: /resets ([^(·]+)/)
            .map { "Resets " + $0.1.trimmingCharacters(in: .whitespaces) }
        return Meter(label: String(match.1), percent: percent, detail: reset ?? "")
    }
}

// MARK: - Copilot

/// Uses the endpoint Copilot editors use. It is undocumented and may change.
func fetchCopilot() throws -> [Meter] {
    try parseCopilot(try run("gh", ["api", "/copilot_internal/user"]))
}

func parseCopilot(_ data: Data) throws -> [Meter] {
    struct Response: Decodable {
        struct Quota: Decodable {
            let entitlement: Double
            let quotaRemaining: Double
            let unlimited: Bool
            let tokenBasedBilling: Bool?
        }
        let quotaResetDate: String
        let quotaSnapshots: [String: Quota]
    }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let response = try decoder.decode(Response.self, from: data)

    // Dictionary keys are not converted by the key strategy on all OS versions.
    guard let quota = response.quotaSnapshots["premium_interactions"]
        ?? response.quotaSnapshots["premiumInteractions"]
    else { throw UsageError(message: "No premium quota in Copilot response") }

    let label = quota.tokenBasedBilling == true ? "Monthly credits" : "Premium requests"
    if quota.unlimited { return [Meter(label: label, percent: 0, detail: "Unlimited")] }
    guard quota.entitlement > 0 else { throw UsageError(message: "No premium quota on this plan") }

    let used = quota.entitlement - quota.quotaRemaining
    return [Meter(
        label: label,
        percent: used / quota.entitlement * 100,
        detail: "\(Int(used.rounded())) of \(Int(quota.entitlement)) · Resets \(shortDate(quotaResetDate: response.quotaResetDate))"
    )]
}

private func shortDate(quotaResetDate text: String) -> String {
    guard let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return text }
    var style = Date.FormatStyle().month(.abbreviated).day()
    style.timeZone = .gmt
    return date.formatted(style)
}
