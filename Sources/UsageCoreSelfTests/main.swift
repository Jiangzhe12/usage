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

let results = [
    runUsageEventTests(),
    runClaudeLogParserTests(),
    runLogDiscoveryTests(),
    runUsageAggregatorTests(),
    runUsageServiceTests()
]

if results.allSatisfy({ $0 }) {
    print("UsageCoreSelfTests: all tests passed")
} else {
    exit(1)
}
