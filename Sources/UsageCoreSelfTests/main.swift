import Foundation
import UsageCore

@discardableResult
func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) -> Bool {
    if actual == expected {
        return true
    }

    FileHandle.standardError.write(Data("FAIL: \(message). Expected \(expected), got \(actual)\n".utf8))
    return false
}

func runUsageEventTests() -> Bool {
    let event = UsageEvent(
        timestamp: Date(timeIntervalSince1970: 100),
        model: "claude-sonnet-4-20250514",
        inputTokens: 10,
        outputTokens: 20,
        cacheCreationInputTokens: 30,
        cacheReadInputTokens: 40,
        sourcePath: "/tmp/sample.jsonl"
    )

    return expectEqual(event.totalTokens, 100, "total tokens includes all token kinds")
}

func runClaudeLogParserTests() -> Bool {
    do {
        let url = fixtureURL("SampleClaudeLog.jsonl")
        let result = try ClaudeLogParser().parseFile(at: url)
        var passed = true

        passed = expectEqual(result.events.count, 2, "parser returns assistant usage events") && passed
        passed = expectEqual(result.events[0].model, "claude-sonnet-4-20250514", "parser reads first model") && passed
        passed = expectEqual(result.events[0].inputTokens, 100, "parser reads input tokens") && passed
        passed = expectEqual(result.events[0].outputTokens, 50, "parser reads output tokens") && passed
        passed = expectEqual(result.events[0].cacheCreationInputTokens, 25, "parser reads cache creation tokens") && passed
        passed = expectEqual(result.events[0].cacheReadInputTokens, 10, "parser reads cache read tokens") && passed
        passed = expectEqual(result.events[0].totalTokens, 185, "parser totals all first event tokens") && passed
        passed = expectEqual(result.events[1].totalTokens, 300, "parser totals second event tokens") && passed

        if result.warningCount < 2 {
            FileHandle.standardError.write(Data("FAIL: parser reports malformed or tokenless rows. Expected at least 2 warnings, got \(result.warningCount)\n".utf8))
            passed = false
        }

        return passed
    } catch {
        FileHandle.standardError.write(Data("FAIL: parser threw error \(error)\n".utf8))
        return false
    }
}

func fixtureURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
        .appendingPathComponent(name)
}

func runLogDiscoveryTests() -> Bool {
    do {
        var passed = true
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let nested = root.appendingPathComponent("projects/example/session")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let log = nested.appendingPathComponent("transcript.jsonl")
        try "{}\n".write(to: log, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: root) }

        let files = try LogDiscovery().jsonlFiles(in: root)
        passed = expectEqual(files.map { $0.resolvingSymlinksInPath() }, [log.resolvingSymlinksInPath()], "discovery finds JSONL files recursively") && passed

        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let missingFiles = try LogDiscovery().jsonlFiles(in: missing)
        passed = expectEqual(missingFiles, [], "discovery returns empty list for missing directory") && passed

        return passed
    } catch {
        FileHandle.standardError.write(Data("FAIL: discovery test threw error \(error)\n".utf8))
        return false
    }
}

func runUsageAggregatorTests() -> Bool {
    let formatter = ISO8601DateFormatter()
    guard let now = formatter.date(from: "2026-06-11T12:00:00Z") else {
        FileHandle.standardError.write(Data("FAIL: test fixture date could not be parsed\n".utf8))
        return false
    }

    let config = UsageConfig(
        logDirectory: URL(fileURLWithPath: "/tmp/unused"),
        sessionTokenLimit: 1_000,
        weeklyTokenLimit: 10_000,
        weeklyResetWeekday: 2,
        weeklyResetHour: 0,
        refreshIntervalSeconds: 60
    )

    let events = [
        usageEvent("2026-06-11T11:00:00Z", total: 100),
        usageEvent("2026-06-11T08:00:00Z", total: 200),
        usageEvent("2026-06-11T06:30:00Z", total: 300),
        usageEvent("2026-06-10T12:00:00Z", total: 400)
    ]

    let snapshot = UsageAggregator().snapshot(events: events, config: config, now: now, warningCount: 0)
    var passed = true
    passed = expectEqual(snapshot.session.totalTokens, 300, "aggregator totals session window") && passed
    passed = expectEqual(snapshot.weekly.totalTokens, 1_000, "aggregator totals current week") && passed
    passed = expectEqual(snapshot.session.percent, 30, "aggregator calculates session percent") && passed
    passed = expectEqual(snapshot.weekly.percent, 10, "aggregator calculates weekly percent") && passed

    let overLimitConfig = UsageConfig(
        logDirectory: URL(fileURLWithPath: "/tmp/unused"),
        sessionTokenLimit: 100,
        weeklyTokenLimit: 100,
        weeklyResetWeekday: 2,
        weeklyResetHour: 0,
        refreshIntervalSeconds: 60
    )
    let overLimitSnapshot = UsageAggregator().snapshot(
        events: [usageEvent("2026-06-11T11:00:00Z", total: 250)],
        config: overLimitConfig,
        now: now,
        warningCount: 0
    )
    passed = expectEqual(overLimitSnapshot.session.percent, 250, "aggregator allows over-limit percent") && passed

    return passed
}

func usageEvent(_ iso: String, total: Int) -> UsageEvent {
    UsageEvent(
        timestamp: ISO8601DateFormatter().date(from: iso)!,
        model: "claude-sonnet-4-20250514",
        inputTokens: total,
        outputTokens: 0,
        cacheCreationInputTokens: 0,
        cacheReadInputTokens: 0,
        sourcePath: "/tmp/sample.jsonl"
    )
}

func runUsageServiceTests() -> Bool {
    do {
        var passed = true
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try FileManager.default.copyItem(
            at: fixtureURL("SampleClaudeLog.jsonl"),
            to: root.appendingPathComponent("sample.jsonl")
        )

        let config = UsageConfig(
            logDirectory: root,
            sessionTokenLimit: 1_000,
            weeklyTokenLimit: 10_000,
            weeklyResetWeekday: 2,
            weeklyResetHour: 0,
            refreshIntervalSeconds: 60
        )
        let now = ISO8601DateFormatter().date(from: "2026-06-11T12:00:00Z")!
        let snapshot = try UsageService().snapshot(config: config, now: now)

        passed = expectEqual(snapshot.weekly.totalTokens, 485, "service builds weekly total from discovered logs") && passed
        passed = expectEqual(snapshot.weekly.percent, 5, "service builds weekly percent from discovered logs") && passed

        let missingConfig = UsageConfig(
            logDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            sessionTokenLimit: 1_000,
            weeklyTokenLimit: 10_000,
            weeklyResetWeekday: 2,
            weeklyResetHour: 0,
            refreshIntervalSeconds: 60
        )
        let missingSnapshot = try UsageService().snapshot(config: missingConfig, now: now)
        passed = expectEqual(missingSnapshot.status, .noLogsFound, "service reports missing logs") && passed

        return passed
    } catch {
        FileHandle.standardError.write(Data("FAIL: service test threw error \(error)\n".utf8))
        return false
    }
}

func runOfficialUsageParserTests() -> Bool {
    let now = Date(timeIntervalSince1970: 1_000)
    let resetAt = Date(timeIntervalSince1970: 2_000)
    let headers: [AnyHashable: Any] = [
        "anthropic-ratelimit-unified-5h-utilization": "0.492",
        "anthropic-ratelimit-unified-5h-reset": "2000"
    ]

    var passed = true
    let usage = OfficialUsageParser().parseRateLimitHeaders(headers, now: now)
    passed = expectEqual(usage.percent, 49, "official parser converts 5h utilization header to percent") && passed
    passed = expectEqual(usage.resetAt, resetAt, "official parser converts 5h reset header to date") && passed

    let expired = OfficialUsageParser().parseRateLimitHeaders([
        "anthropic-ratelimit-unified-5h-utilization": "0.9",
        "anthropic-ratelimit-unified-5h-reset": "900"
    ], now: now)
    passed = expectEqual(expired.percent, 0, "official parser reports zero when 5h reset is in the past") && passed

    let overLimit = OfficialUsageParser().parseRateLimitHeaders([
        "anthropic-ratelimit-unified-5h-utilization": "1.04",
        "anthropic-ratelimit-unified-5h-reset": "2000"
    ], now: now)
    passed = expectEqual(overLimit.percent, 104, "official parser preserves over-limit 5h utilization") && passed

    let webJSON = """
    {"five_hour":{"utilization":9,"resets_at":"1970-01-01T00:33:20.000Z"}}
    """
    if let data = webJSON.data(using: .utf8),
       let webUsage = try? OfficialUsageParser().parseWebUsageJSON(data, now: now) {
        passed = expectEqual(webUsage.percent, 9, "official parser reads claude.ai five_hour utilization") && passed
        passed = expectEqual(webUsage.resetAt, resetAt, "official parser reads claude.ai five_hour reset") && passed
    } else {
        FileHandle.standardError.write(Data("FAIL: official parser could not parse web usage JSON\n".utf8))
        passed = false
    }

    return passed
}

func runClaudeSessionKeyProviderTests() -> Bool {
    do {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try "  sk-ant-sid01-test-session-key  \n".write(
            to: root.appendingPathComponent(".claude-session-key"),
            atomically: true,
            encoding: .utf8
        )

        let provider = ClaudeSessionKeyProvider(homeDirectory: root)
        var passed = true
        passed = expectEqual(provider.sessionKey(), "sk-ant-sid01-test-session-key", "session key provider reads trimmed home file") && passed

        let nestedRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let nestedClaudeDirectory = nestedRoot.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: nestedClaudeDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: nestedRoot) }

        try "nested-session-key".write(
            to: nestedClaudeDirectory.appendingPathComponent(".claude-session-key"),
            atomically: true,
            encoding: .utf8
        )
        passed = expectEqual(
            ClaudeSessionKeyProvider(homeDirectory: nestedRoot).sessionKey(),
            "nested-session-key",
            "session key provider reads nested fallback file"
        ) && passed

        return passed
    } catch {
        FileHandle.standardError.write(Data("FAIL: session key provider test threw error \(error)\n".utf8))
        return false
    }
}

func runClaudeCodeCredentialParserTests() -> Bool {
    let futureExpiry = Date(timeIntervalSince1970: 2_000)
    let json = """
    {"claudeAiOauth":{"accessToken":"test-access-token","refreshToken":"test-refresh-token","expiresAt":2000,"scopes":["user:profile","user:inference"],"subscriptionType":"max"}}
    """

    var passed = true
    let parser = ClaudeCodeCredentialParser()
    passed = expectEqual(parser.accessToken(from: json), "test-access-token", "credential parser extracts access token") && passed
    passed = expectEqual(parser.refreshToken(from: json), "test-refresh-token", "credential parser extracts refresh token") && passed
    passed = expectEqual(parser.scopes(from: json), ["user:profile", "user:inference"], "credential parser extracts scopes") && passed
    passed = expectEqual(parser.isExpired(json, now: Date(timeIntervalSince1970: 1_000)), false, "credential parser treats future expiry as valid") && passed
    passed = expectEqual(parser.isExpired(json, now: futureExpiry.addingTimeInterval(1)), true, "credential parser detects expired credentials") && passed

    return passed
}

func runClaudeCodeCredentialProviderTests() -> Bool {
    do {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let validJSON = """
        {"claudeAiOauth":{"accessToken":"valid-access-token","refreshToken":"unused-refresh-token","expiresAt":3000000}}
        """
        try validJSON.write(to: root.appendingPathComponent("credentials.json"), atomically: true, encoding: .utf8)
        var passed = true
        passed = expectEqual(
            try? ClaudeCodeCredentialProvider(credentialDirectory: root, allowsKeychainLookup: false).accessToken(now: Date(timeIntervalSince1970: 1_000)),
            "valid-access-token",
            "credential provider returns unexpired CLI OAuth token"
        ) && passed

        let expiredJSON = """
        {"claudeAiOauth":{"accessToken":"expired-access-token","refreshToken":"must-not-refresh","expiresAt":1000}}
        """
        try expiredJSON.write(to: root.appendingPathComponent("credentials.json"), atomically: true, encoding: .utf8)
        let expiredToken = try? ClaudeCodeCredentialProvider(
            credentialDirectory: root,
            allowsKeychainLookup: false
        ).accessToken(now: Date(timeIntervalSince1970: 2_000))
        passed = expectEqual(expiredToken, nil, "credential provider skips expired CLI OAuth token without refreshing") && passed

        return passed
    } catch {
        FileHandle.standardError.write(
            Data("FAIL: credential provider test threw error \(error)\n".utf8)
        )
        return false
    }
}

func runUsageProgressLevelTests() -> Bool {
    var passed = true
    passed = expectEqual(UsageProgressLevel.level(for: nil), .unavailable, "progress level treats missing percent as unavailable") && passed
    passed = expectEqual(UsageProgressLevel.level(for: 49), .low, "progress level treats low usage as low") && passed
    passed = expectEqual(UsageProgressLevel.level(for: 70), .elevated, "progress level treats 70 percent as elevated") && passed
    passed = expectEqual(UsageProgressLevel.level(for: 90), .high, "progress level treats 90 percent as high") && passed
    passed = expectEqual(UsageProgressLevel.level(for: 104), .high, "progress level treats over-limit usage as high") && passed
    return passed
}

func runUsageDisplayFormatterTests() -> Bool {
    let formatter = UsageDisplayFormatter()
    let resetAt = Date(timeIntervalSince1970: 1_780_000_800)
    let timeZone = TimeZone(secondsFromGMT: 8 * 60 * 60)!

    var passed = true
    passed = expectEqual(formatter.label(for: OfficialUsage(percent: nil, resetAt: resetAt), timeZone: timeZone), "--%", "display formatter shows missing percent") && passed
    passed = expectEqual(formatter.label(for: OfficialUsage(percent: 49, resetAt: resetAt), timeZone: timeZone), "49%", "display formatter hides reset time at or below limit") && passed
    passed = expectEqual(formatter.label(for: OfficialUsage(percent: 70, resetAt: resetAt), timeZone: timeZone), "70% 04:40", "display formatter shows reset time at elevated usage") && passed
    passed = expectEqual(formatter.label(for: OfficialUsage(percent: 100, resetAt: resetAt), timeZone: timeZone), "100% 04:40", "display formatter shows reset time at exactly 100 percent") && passed
    passed = expectEqual(formatter.label(for: OfficialUsage(percent: 104, resetAt: resetAt), timeZone: timeZone), "104% 04:40", "display formatter shows reset time over limit") && passed
    let elevatedParts = formatter.parts(for: OfficialUsage(percent: 104, resetAt: resetAt), timeZone: timeZone)
    passed = expectEqual(elevatedParts.percentText, "104%", "display formatter separates percent text") && passed
    passed = expectEqual(elevatedParts.resetTimeText, "04:40", "display formatter separates reset time text") && passed
    passed = expectEqual(elevatedParts.combinedText, "104% 04:40", "display formatter keeps combined text") && passed
    let lowParts = formatter.parts(for: OfficialUsage(percent: 49, resetAt: resetAt), timeZone: timeZone)
    passed = expectEqual(lowParts.percentText, "49%", "display formatter separates low percent text") && passed
    passed = expectEqual(lowParts.resetTimeText, nil, "display formatter hides reset time in parts below elevated usage") && passed
    return passed
}

let results = [
    runUsageEventTests(),
    runClaudeLogParserTests(),
    runLogDiscoveryTests(),
    runUsageAggregatorTests(),
    runUsageServiceTests(),
    runOfficialUsageParserTests(),
    runClaudeSessionKeyProviderTests(),
    runClaudeCodeCredentialParserTests(),
    runClaudeCodeCredentialProviderTests(),
    runUsageProgressLevelTests(),
    runUsageDisplayFormatterTests()
]

if results.allSatisfy({ $0 }) {
    print("UsageCoreSelfTests: all tests passed")
} else {
    exit(1)
}
