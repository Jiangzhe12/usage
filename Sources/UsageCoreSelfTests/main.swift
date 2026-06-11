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

let results = [
    runUsageEventTests(),
    runClaudeLogParserTests(),
    runLogDiscoveryTests()
]

if results.allSatisfy({ $0 }) {
    print("UsageCoreSelfTests: all tests passed")
} else {
    exit(1)
}
