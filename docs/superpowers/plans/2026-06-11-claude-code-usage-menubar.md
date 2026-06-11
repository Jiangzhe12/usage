# Claude Code Usage Menu Bar Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native macOS menu bar utility that reads local Claude Code JSONL logs and displays session and weekly token usage as progress percentages.

**Architecture:** Use a Swift Package so the project builds with Command Line Tools via `swift build`. Put log parsing, aggregation, reset math, and configuration models in a testable `UsageCore` library. Put the macOS shell in `ClaudeUsageApp`, using AppKit `NSStatusItem` for the menu bar item and SwiftUI views inside an `NSPopover`.

**Tech Stack:** Swift 6, Swift Package Manager, Foundation, AppKit, SwiftUI, XCTest.

---

Spec: `docs/superpowers/specs/2026-06-11-claude-code-usage-menubar-design.md`

## File Structure

- Create `Package.swift`: SwiftPM manifest with a `UsageCore` library, `ClaudeUsageApp` executable, and `UsageCoreTests`.
- Create `Sources/UsageCore/UsageEvent.swift`: normalized parsed token event.
- Create `Sources/UsageCore/UsageConfig.swift`: user-configurable limits and reset settings.
- Create `Sources/UsageCore/UsageSnapshot.swift`: display-ready aggregate state.
- Create `Sources/UsageCore/ClaudeLogParser.swift`: JSONL parser for Claude Code assistant usage records.
- Create `Sources/UsageCore/LogDiscovery.swift`: recursive discovery of candidate `.jsonl` logs under `~/.claude`.
- Create `Sources/UsageCore/UsageAggregator.swift`: session and weekly aggregation logic.
- Create `Sources/UsageCore/UsageService.swift`: orchestration from config to snapshot.
- Create `Sources/ClaudeUsageApp/main.swift`: AppKit executable entry point.
- Create `Sources/ClaudeUsageApp/AppDelegate.swift`: app entry point, status item, popover, refresh timer.
- Create `Sources/ClaudeUsageApp/AppState.swift`: observable UI state and refresh actions.
- Create `Sources/ClaudeUsageApp/StatusBarIconRenderer.swift`: compact Week/Session menu bar progress image.
- Create `Sources/ClaudeUsageApp/Views/UsagePopoverView.swift`: popover layout.
- Create `Sources/ClaudeUsageApp/Views/UsageCardView.swift`: reusable usage card.
- Create `Sources/ClaudeUsageApp/Views/ProgressBarView.swift`: stable progress bar component.
- Create `Sources/ClaudeUsageApp/Views/SettingsView.swift`: local settings form.
- Create `Tests/UsageCoreTests/Fixtures/SampleClaudeLog.jsonl`: sanitized Claude Code-style usage fixture.
- Create `Tests/UsageCoreTests/ClaudeLogParserTests.swift`: parser behavior.
- Create `Tests/UsageCoreTests/LogDiscoveryTests.swift`: file discovery behavior.
- Create `Tests/UsageCoreTests/UsageAggregatorTests.swift`: session/week math.
- Create `Tests/UsageCoreTests/UsageServiceTests.swift`: end-to-end snapshot from fixtures.
- Create `README.md`: build, run, and configuration notes.

## Chunk 1: Swift Package Skeleton

### Task 1: Create Buildable SwiftPM Layout

**Files:**
- Create: `Package.swift`
- Create: `Sources/UsageCore/UsageEvent.swift`
- Create: `Sources/ClaudeUsageApp/main.swift`
- Create: `Sources/ClaudeUsageApp/AppDelegate.swift`
- Create: `Tests/UsageCoreTests/UsageEventTests.swift`

- [ ] **Step 1: Write the failing smoke test**

Create `Tests/UsageCoreTests/UsageEventTests.swift`:

```swift
import XCTest
@testable import UsageCore

final class UsageEventTests: XCTestCase {
    func testTotalTokensIncludesAllTokenKinds() {
        let event = UsageEvent(
            timestamp: Date(timeIntervalSince1970: 100),
            model: "claude-sonnet-4-20250514",
            inputTokens: 10,
            outputTokens: 20,
            cacheCreationInputTokens: 30,
            cacheReadInputTokens: 40,
            sourcePath: "/tmp/sample.jsonl"
        )

        XCTAssertEqual(event.totalTokens, 100)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter UsageEventTests`

Expected: FAIL because `Package.swift` and `UsageEvent` do not exist yet.

- [ ] **Step 3: Create `Package.swift`**

Use this package layout:

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudeUsage",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "UsageCore", targets: ["UsageCore"]),
        .executable(name: "ClaudeUsageApp", targets: ["ClaudeUsageApp"])
    ],
    targets: [
        .target(name: "UsageCore"),
        .executableTarget(
            name: "ClaudeUsageApp",
            dependencies: ["UsageCore"]
        ),
        .testTarget(
            name: "UsageCoreTests",
            dependencies: ["UsageCore"]
        )
    ]
)
```

- [ ] **Step 4: Create minimal `UsageEvent`**

Create `Sources/UsageCore/UsageEvent.swift`:

```swift
import Foundation

public struct UsageEvent: Equatable, Sendable {
    public let timestamp: Date
    public let model: String
    public let inputTokens: Int
    public let outputTokens: Int
    public let cacheCreationInputTokens: Int
    public let cacheReadInputTokens: Int
    public let sourcePath: String

    public var totalTokens: Int {
        inputTokens + outputTokens + cacheCreationInputTokens + cacheReadInputTokens
    }

    public init(
        timestamp: Date,
        model: String,
        inputTokens: Int,
        outputTokens: Int,
        cacheCreationInputTokens: Int,
        cacheReadInputTokens: Int,
        sourcePath: String
    ) {
        self.timestamp = timestamp
        self.model = model
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheCreationInputTokens = cacheCreationInputTokens
        self.cacheReadInputTokens = cacheReadInputTokens
        self.sourcePath = sourcePath
    }
}
```

- [ ] **Step 5: Create minimal app entry point**

Create `Sources/ClaudeUsageApp/main.swift`:

```swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

Create `Sources/ClaudeUsageApp/AppDelegate.swift`:

```swift
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
    }
}
```

- [ ] **Step 6: Run tests and build**

Run: `swift test --filter UsageEventTests`

Expected: PASS.

Run: `swift build`

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources Tests
git commit -m "chore: add Swift package skeleton"
```

## Chunk 2: Claude Log Parsing

### Task 2: Parse Claude Code JSONL Usage Records

**Files:**
- Create: `Sources/UsageCore/ClaudeLogParser.swift`
- Create: `Tests/UsageCoreTests/Fixtures/SampleClaudeLog.jsonl`
- Create: `Tests/UsageCoreTests/ClaudeLogParserTests.swift`

- [ ] **Step 1: Add sanitized fixture**

Create `Tests/UsageCoreTests/Fixtures/SampleClaudeLog.jsonl` with only synthetic content:

```jsonl
{"type":"user","timestamp":"2026-06-11T08:00:00Z","message":{"role":"user","content":"synthetic prompt"}}
{"type":"assistant","timestamp":"2026-06-11T08:01:00Z","message":{"role":"assistant","model":"claude-sonnet-4-20250514","usage":{"input_tokens":100,"output_tokens":50,"cache_creation_input_tokens":25,"cache_read_input_tokens":10}}}
{"type":"assistant","timestamp":"2026-06-11T09:01:00Z","message":{"role":"assistant","model":"claude-opus-4-20250514","usage":{"input_tokens":200,"output_tokens":100}}}
{"type":"assistant","timestamp":"not-a-date","message":{"role":"assistant","model":"claude-sonnet-4-20250514","usage":{"input_tokens":1,"output_tokens":1}}}
{"type":"assistant","timestamp":"2026-06-11T10:01:00Z","message":{"role":"assistant","model":"claude-sonnet-4-20250514"}}
```

- [ ] **Step 2: Write failing parser tests**

Create `Tests/UsageCoreTests/ClaudeLogParserTests.swift`:

```swift
import XCTest
@testable import UsageCore

final class ClaudeLogParserTests: XCTestCase {
    func testParsesAssistantUsageEventsFromJSONL() throws {
        let url = fixtureURL("SampleClaudeLog.jsonl")
        let result = try ClaudeLogParser().parseFile(at: url)

        XCTAssertEqual(result.events.count, 2)
        XCTAssertEqual(result.events[0].model, "claude-sonnet-4-20250514")
        XCTAssertEqual(result.events[0].inputTokens, 100)
        XCTAssertEqual(result.events[0].outputTokens, 50)
        XCTAssertEqual(result.events[0].cacheCreationInputTokens, 25)
        XCTAssertEqual(result.events[0].cacheReadInputTokens, 10)
        XCTAssertEqual(result.events[0].totalTokens, 185)
        XCTAssertEqual(result.events[1].totalTokens, 300)
    }

    func testSkipsMalformedOrTokenlessRowsAndReportsWarnings() throws {
        let url = fixtureURL("SampleClaudeLog.jsonl")
        let result = try ClaudeLogParser().parseFile(at: url)

        XCTAssertGreaterThanOrEqual(result.warningCount, 2)
    }

    private func fixtureURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent(name)
    }
}
```

- [ ] **Step 3: Run tests to verify failure**

Run: `swift test --filter ClaudeLogParserTests`

Expected: FAIL because `ClaudeLogParser` does not exist.

- [ ] **Step 4: Implement parser result and parser**

Create `Sources/UsageCore/ClaudeLogParser.swift`:

```swift
import Foundation

public struct ParseResult: Equatable, Sendable {
    public let events: [UsageEvent]
    public let warningCount: Int

    public init(events: [UsageEvent], warningCount: Int) {
        self.events = events
        self.warningCount = warningCount
    }
}

public struct ClaudeLogParser {
    private let decoder = JSONDecoder()
    private let isoFormatter = ISO8601DateFormatter()

    public init() {}

    public func parseFile(at url: URL) throws -> ParseResult {
        let data = try Data(contentsOf: url)
        let content = String(decoding: data, as: UTF8.self)
        var events: [UsageEvent] = []
        var warnings = 0

        for line in content.split(whereSeparator: \.isNewline) {
            do {
                guard let event = try parseLine(String(line), sourcePath: url.path) else {
                    warnings += 1
                    continue
                }
                events.append(event)
            } catch {
                warnings += 1
            }
        }

        return ParseResult(events: events, warningCount: warnings)
    }

    private func parseLine(_ line: String, sourcePath: String) throws -> UsageEvent? {
        let data = Data(line.utf8)
        let record = try decoder.decode(ClaudeRecord.self, from: data)

        guard record.type == "assistant",
              let timestampText = record.timestamp,
              let timestamp = isoFormatter.date(from: timestampText),
              let model = record.message?.model,
              let usage = record.message?.usage
        else {
            return nil
        }

        let total = usage.inputTokens + usage.outputTokens + usage.cacheCreationInputTokens + usage.cacheReadInputTokens
        guard total > 0 else { return nil }

        return UsageEvent(
            timestamp: timestamp,
            model: model,
            inputTokens: usage.inputTokens,
            outputTokens: usage.outputTokens,
            cacheCreationInputTokens: usage.cacheCreationInputTokens,
            cacheReadInputTokens: usage.cacheReadInputTokens,
            sourcePath: sourcePath
        )
    }
}

private struct ClaudeRecord: Decodable {
    let type: String?
    let timestamp: String?
    let message: ClaudeMessage?
}

private struct ClaudeMessage: Decodable {
    let role: String?
    let model: String?
    let usage: ClaudeUsage?
}

private struct ClaudeUsage: Decodable {
    let inputTokens: Int
    let outputTokens: Int
    let cacheCreationInputTokens: Int
    let cacheReadInputTokens: Int

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        inputTokens = try container.decodeIfPresent(Int.self, forKey: .inputTokens) ?? 0
        outputTokens = try container.decodeIfPresent(Int.self, forKey: .outputTokens) ?? 0
        cacheCreationInputTokens = try container.decodeIfPresent(Int.self, forKey: .cacheCreationInputTokens) ?? 0
        cacheReadInputTokens = try container.decodeIfPresent(Int.self, forKey: .cacheReadInputTokens) ?? 0
    }
}
```

- [ ] **Step 5: Run parser tests**

Run: `swift test --filter ClaudeLogParserTests`

Expected: PASS.

- [ ] **Step 6: Run all tests**

Run: `swift test`

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add Sources/UsageCore/ClaudeLogParser.swift Tests/UsageCoreTests
git commit -m "feat: parse Claude Code usage logs"
```

## Chunk 3: Discovery, Aggregation, and Snapshots

### Task 3: Discover Claude Log Files

**Files:**
- Create: `Sources/UsageCore/LogDiscovery.swift`
- Create: `Tests/UsageCoreTests/LogDiscoveryTests.swift`

- [ ] **Step 1: Write failing discovery tests**

Create `Tests/UsageCoreTests/LogDiscoveryTests.swift`:

```swift
import XCTest
@testable import UsageCore

final class LogDiscoveryTests: XCTestCase {
    func testFindsJSONLFilesRecursively() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let nested = root.appendingPathComponent("projects/example/session")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let log = nested.appendingPathComponent("transcript.jsonl")
        try "{}\n".write(to: log, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: root) }

        let files = try LogDiscovery().jsonlFiles(in: root)

        XCTAssertEqual(files, [log])
    }

    func testMissingDirectoryReturnsEmptyList() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        let files = try LogDiscovery().jsonlFiles(in: missing)

        XCTAssertEqual(files, [])
    }
}
```

- [ ] **Step 2: Run test to verify failure**

Run: `swift test --filter LogDiscoveryTests`

Expected: FAIL because `LogDiscovery` does not exist.

- [ ] **Step 3: Implement discovery**

Create `Sources/UsageCore/LogDiscovery.swift`:

```swift
import Foundation

public struct LogDiscovery {
    public init() {}

    public func defaultClaudeDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
    }

    public func jsonlFiles(in root: URL) throws -> [URL] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            return []
        }

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var files: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "jsonl" {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey])
            if values.isRegularFile == true {
                files.append(url)
            }
        }

        return files.sorted { $0.path < $1.path }
    }
}
```

- [ ] **Step 4: Run discovery tests**

Run: `swift test --filter LogDiscoveryTests`

Expected: PASS.

### Task 4: Aggregate Usage into Session and Week Snapshots

**Files:**
- Create: `Sources/UsageCore/UsageConfig.swift`
- Create: `Sources/UsageCore/UsageSnapshot.swift`
- Create: `Sources/UsageCore/UsageAggregator.swift`
- Create: `Tests/UsageCoreTests/UsageAggregatorTests.swift`

- [ ] **Step 1: Write failing aggregation tests**

Create `Tests/UsageCoreTests/UsageAggregatorTests.swift`:

```swift
import XCTest
@testable import UsageCore

final class UsageAggregatorTests: XCTestCase {
    func testAggregatesFiveHourSessionAndCurrentWeek() {
        let now = ISO8601DateFormatter().date(from: "2026-06-11T12:00:00Z")!
        let config = UsageConfig(
            logDirectory: URL(fileURLWithPath: "/tmp/unused"),
            sessionTokenLimit: 1_000,
            weeklyTokenLimit: 10_000,
            weeklyResetWeekday: 2,
            weeklyResetHour: 0,
            refreshIntervalSeconds: 60
        )
        let events = [
            event("2026-06-11T11:00:00Z", total: 100),
            event("2026-06-11T08:00:00Z", total: 200),
            event("2026-06-11T06:30:00Z", total: 300),
            event("2026-06-10T12:00:00Z", total: 400)
        ]

        let snapshot = UsageAggregator().snapshot(events: events, config: config, now: now, warningCount: 0)

        XCTAssertEqual(snapshot.session.totalTokens, 300)
        XCTAssertEqual(snapshot.weekly.totalTokens, 1_000)
        XCTAssertEqual(snapshot.session.percent, 30)
        XCTAssertEqual(snapshot.weekly.percent, 10)
    }

    func testPercentCanExceedHundred() {
        let now = ISO8601DateFormatter().date(from: "2026-06-11T12:00:00Z")!
        let config = UsageConfig(
            logDirectory: URL(fileURLWithPath: "/tmp/unused"),
            sessionTokenLimit: 100,
            weeklyTokenLimit: 100,
            weeklyResetWeekday: 2,
            weeklyResetHour: 0,
            refreshIntervalSeconds: 60
        )

        let snapshot = UsageAggregator().snapshot(
            events: [event("2026-06-11T11:00:00Z", total: 250)],
            config: config,
            now: now,
            warningCount: 0
        )

        XCTAssertEqual(snapshot.session.percent, 250)
    }

    private func event(_ iso: String, total: Int) -> UsageEvent {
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
}
```

- [ ] **Step 2: Run tests to verify failure**

Run: `swift test --filter UsageAggregatorTests`

Expected: FAIL because config, snapshot, and aggregator types do not exist.

- [ ] **Step 3: Implement config and snapshot models**

Create `Sources/UsageCore/UsageConfig.swift`:

```swift
import Foundation

public struct UsageConfig: Equatable, Sendable {
    public var logDirectory: URL
    public var sessionTokenLimit: Int
    public var weeklyTokenLimit: Int
    public var weeklyResetWeekday: Int
    public var weeklyResetHour: Int
    public var refreshIntervalSeconds: TimeInterval

    public init(
        logDirectory: URL,
        sessionTokenLimit: Int,
        weeklyTokenLimit: Int,
        weeklyResetWeekday: Int,
        weeklyResetHour: Int,
        refreshIntervalSeconds: TimeInterval
    ) {
        self.logDirectory = logDirectory
        self.sessionTokenLimit = sessionTokenLimit
        self.weeklyTokenLimit = weeklyTokenLimit
        self.weeklyResetWeekday = weeklyResetWeekday
        self.weeklyResetHour = weeklyResetHour
        self.refreshIntervalSeconds = refreshIntervalSeconds
    }

    public static func defaults(fileManager: FileManager = .default) -> UsageConfig {
        UsageConfig(
            logDirectory: fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".claude"),
            sessionTokenLimit: 200_000,
            weeklyTokenLimit: 2_000_000,
            weeklyResetWeekday: 2,
            weeklyResetHour: 0,
            refreshIntervalSeconds: 60
        )
    }
}
```

Create `Sources/UsageCore/UsageSnapshot.swift`:

```swift
import Foundation

public struct UsageSnapshot: Equatable, Sendable {
    public var status: UsageStatus
    public var session: UsageBucket
    public var weekly: UsageBucket
    public var modelBreakdown: [ModelUsage]
    public var warningCount: Int

    public init(
        status: UsageStatus,
        session: UsageBucket,
        weekly: UsageBucket,
        modelBreakdown: [ModelUsage],
        warningCount: Int
    ) {
        self.status = status
        self.session = session
        self.weekly = weekly
        self.modelBreakdown = modelBreakdown
        self.warningCount = warningCount
    }
}

public enum UsageStatus: Equatable, Sendable {
    case operational
    case noLogsFound
    case noTokenRecords
    case partialWarnings
    case failed(String)
}

public struct UsageBucket: Equatable, Sendable {
    public var totalTokens: Int
    public var limitTokens: Int
    public var percent: Int?
    public var resetAt: Date
}

public struct ModelUsage: Equatable, Sendable {
    public var model: String
    public var totalTokens: Int
}
```

- [ ] **Step 4: Implement aggregator**

Create `Sources/UsageCore/UsageAggregator.swift`:

```swift
import Foundation

public struct UsageAggregator {
    private let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func snapshot(events: [UsageEvent], config: UsageConfig, now: Date, warningCount: Int) -> UsageSnapshot {
        let sessionStart = now.addingTimeInterval(-5 * 60 * 60)
        let sessionEvents = events.filter { $0.timestamp >= sessionStart && $0.timestamp <= now }
        let weekStart = weeklyResetStart(now: now, config: config)
        let weeklyEvents = events.filter { $0.timestamp >= weekStart && $0.timestamp <= now }

        let status: UsageStatus
        if events.isEmpty {
            status = .noTokenRecords
        } else if warningCount > 0 {
            status = .partialWarnings
        } else {
            status = .operational
        }

        return UsageSnapshot(
            status: status,
            session: UsageBucket(
                totalTokens: sessionEvents.map(\.totalTokens).reduce(0, +),
                limitTokens: config.sessionTokenLimit,
                percent: percent(used: sessionEvents.map(\.totalTokens).reduce(0, +), limit: config.sessionTokenLimit),
                resetAt: now.addingTimeInterval(5 * 60 * 60)
            ),
            weekly: UsageBucket(
                totalTokens: weeklyEvents.map(\.totalTokens).reduce(0, +),
                limitTokens: config.weeklyTokenLimit,
                percent: percent(used: weeklyEvents.map(\.totalTokens).reduce(0, +), limit: config.weeklyTokenLimit),
                resetAt: nextWeeklyReset(after: now, config: config)
            ),
            modelBreakdown: modelBreakdown(from: weeklyEvents),
            warningCount: warningCount
        )
    }

    private func percent(used: Int, limit: Int) -> Int? {
        guard limit > 0 else { return nil }
        return Int((Double(used) / Double(limit) * 100).rounded())
    }

    private func modelBreakdown(from events: [UsageEvent]) -> [ModelUsage] {
        Dictionary(grouping: events, by: \.model)
            .map { ModelUsage(model: $0.key, totalTokens: $0.value.map(\.totalTokens).reduce(0, +)) }
            .sorted { $0.totalTokens > $1.totalTokens }
    }

    private func weeklyResetStart(now: Date, config: UsageConfig) -> Date {
        var components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        components.weekday = config.weeklyResetWeekday
        components.hour = config.weeklyResetHour
        components.minute = 0
        components.second = 0
        let candidate = calendar.date(from: components) ?? now
        return candidate <= now ? candidate : calendar.date(byAdding: .day, value: -7, to: candidate) ?? candidate
    }

    private func nextWeeklyReset(after now: Date, config: UsageConfig) -> Date {
        let start = weeklyResetStart(now: now, config: config)
        return calendar.date(byAdding: .day, value: 7, to: start) ?? now
    }
}
```

- [ ] **Step 5: Run aggregation tests**

Run: `swift test --filter UsageAggregatorTests`

Expected: PASS.

- [ ] **Step 6: Run all tests**

Run: `swift test`

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add Sources/UsageCore Tests/UsageCoreTests
git commit -m "feat: aggregate Claude usage windows"
```

### Task 5: Add End-to-End Usage Service

**Files:**
- Create: `Sources/UsageCore/UsageService.swift`
- Create: `Tests/UsageCoreTests/UsageServiceTests.swift`

- [ ] **Step 1: Write failing service test**

Create `Tests/UsageCoreTests/UsageServiceTests.swift`:

```swift
import XCTest
@testable import UsageCore

final class UsageServiceTests: XCTestCase {
    func testBuildsSnapshotFromDiscoveredLogs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fixture = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("SampleClaudeLog.jsonl")
        try FileManager.default.copyItem(at: fixture, to: root.appendingPathComponent("sample.jsonl"))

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

        XCTAssertEqual(snapshot.weekly.totalTokens, 485)
        XCTAssertEqual(snapshot.weekly.percent, 5)
    }

    func testMissingLogsReturnsNoLogsFound() throws {
        let config = UsageConfig(
            logDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            sessionTokenLimit: 1_000,
            weeklyTokenLimit: 10_000,
            weeklyResetWeekday: 2,
            weeklyResetHour: 0,
            refreshIntervalSeconds: 60
        )

        let snapshot = try UsageService().snapshot(config: config, now: Date())

        XCTAssertEqual(snapshot.status, .noLogsFound)
    }
}
```

- [ ] **Step 2: Run test to verify failure**

Run: `swift test --filter UsageServiceTests`

Expected: FAIL because `UsageService` does not exist.

- [ ] **Step 3: Implement service**

Create `Sources/UsageCore/UsageService.swift`:

```swift
import Foundation

public struct UsageService {
    private let discovery: LogDiscovery
    private let parser: ClaudeLogParser
    private let aggregator: UsageAggregator

    public init(
        discovery: LogDiscovery = LogDiscovery(),
        parser: ClaudeLogParser = ClaudeLogParser(),
        aggregator: UsageAggregator = UsageAggregator()
    ) {
        self.discovery = discovery
        self.parser = parser
        self.aggregator = aggregator
    }

    public func snapshot(config: UsageConfig, now: Date = Date()) throws -> UsageSnapshot {
        let files = try discovery.jsonlFiles(in: config.logDirectory)
        guard !files.isEmpty else {
            return UsageSnapshot(
                status: .noLogsFound,
                session: UsageBucket(totalTokens: 0, limitTokens: config.sessionTokenLimit, percent: 0, resetAt: now.addingTimeInterval(5 * 60 * 60)),
                weekly: UsageBucket(totalTokens: 0, limitTokens: config.weeklyTokenLimit, percent: 0, resetAt: now),
                modelBreakdown: [],
                warningCount: 0
            )
        }

        var events: [UsageEvent] = []
        var warnings = 0
        for file in files {
            let result = try parser.parseFile(at: file)
            events.append(contentsOf: result.events)
            warnings += result.warningCount
        }

        return aggregator.snapshot(events: events, config: config, now: now, warningCount: warnings)
    }
}
```

- [ ] **Step 4: Run service tests**

Run: `swift test --filter UsageServiceTests`

Expected: PASS.

- [ ] **Step 5: Run all tests**

Run: `swift test`

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/UsageCore Tests/UsageCoreTests
git commit -m "feat: build usage snapshots from logs"
```

## Chunk 4: Menu Bar UI

### Task 6: Add App State and Settings Persistence

**Files:**
- Create: `Sources/ClaudeUsageApp/AppState.swift`
- Create: `Sources/ClaudeUsageApp/StatusBarIconRenderer.swift`
- Modify: `Sources/ClaudeUsageApp/AppDelegate.swift`

- [ ] **Step 1: Implement app state**

Create `Sources/ClaudeUsageApp/AppState.swift`:

```swift
import Foundation
import Observation
import UsageCore

@Observable
final class AppState {
    var config: UsageConfig
    var snapshot: UsageSnapshot?
    var errorMessage: String?

    private let service = UsageService()

    init(config: UsageConfig = .defaults()) {
        self.config = config
    }

    func refresh() {
        do {
            snapshot = try service.snapshot(config: config)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
```

- [ ] **Step 2: Create status bar icon renderer**

Create `Sources/ClaudeUsageApp/StatusBarIconRenderer.swift`:

```swift
import AppKit
import UsageCore

struct StatusBarIconRenderer {
    static func image(snapshot: UsageSnapshot?) -> NSImage {
        let image = NSImage(size: NSSize(width: 58, height: 18))
        image.lockFocus()
        drawBar(x: 4, y: 10, percent: snapshot?.weekly.percent, color: .systemGreen)
        drawBar(x: 32, y: 10, percent: snapshot?.session.percent, color: .systemOrange)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    private static func drawBar(x: CGFloat, y: CGFloat, percent: Int?, color: NSColor) {
        let background = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 22, height: 6), xRadius: 3, yRadius: 3)
        NSColor.separatorColor.withAlphaComponent(0.45).setFill()
        background.fill()

        let clamped = max(0, min(percent ?? 0, 100))
        let foregroundWidth = 22 * CGFloat(clamped) / 100
        guard foregroundWidth > 0 else { return }

        let foreground = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: foregroundWidth, height: 6), xRadius: 3, yRadius: 3)
        color.setFill()
        foreground.fill()
    }
}
```

- [ ] **Step 3: Build to catch compile errors**

Run: `swift build`

Expected: PASS. If `Observation` is unavailable in the local SDK, replace it with `ObservableObject` and `@Published`.

- [ ] **Step 4: Commit**

```bash
git add Sources/ClaudeUsageApp/AppState.swift Sources/ClaudeUsageApp/StatusBarIconRenderer.swift
git commit -m "feat: add usage app state"
```

### Task 7: Build SwiftUI Usage Views

**Files:**
- Create: `Sources/ClaudeUsageApp/Views/ProgressBarView.swift`
- Create: `Sources/ClaudeUsageApp/Views/UsageCardView.swift`
- Create: `Sources/ClaudeUsageApp/Views/UsagePopoverView.swift`
- Create: `Sources/ClaudeUsageApp/Views/SettingsView.swift`

- [ ] **Step 1: Create progress bar view**

Create `Sources/ClaudeUsageApp/Views/ProgressBarView.swift`:

```swift
import SwiftUI

struct ProgressBarView: View {
    let percent: Int?
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * CGFloat(min(Double(percent ?? 0), 100) / 100.0))
            }
        }
        .frame(height: 10)
    }
}
```

- [ ] **Step 2: Create usage card view**

Create `Sources/ClaudeUsageApp/Views/UsageCardView.swift`:

```swift
import SwiftUI
import UsageCore

struct UsageCardView: View {
    let title: String
    let subtitle: String
    let bucket: UsageBucket
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 24, weight: .bold))
                    Text(subtitle).font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                }
                Spacer()
                Text(bucket.percent.map { "\($0)%" } ?? "--")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(color)
            }

            ProgressBarView(percent: bucket.percent, color: color)

            Text("Resets \(bucket.resetAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08)))
    }
}
```

- [ ] **Step 3: Create popover view**

Create `Sources/ClaudeUsageApp/Views/UsagePopoverView.swift`:

```swift
import SwiftUI
import UsageCore

struct UsagePopoverView: View {
    var state: AppState
    @State private var showingSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider().overlay(Color.white.opacity(0.14))

            if let snapshot = state.snapshot {
                UsageCardView(title: "Session Usage", subtitle: "5-hour rolling window", bucket: snapshot.session, color: .orange)
                UsageCardView(title: "All models", subtitle: "Weekly", bucket: snapshot.weekly, color: .green)
            } else {
                Text(state.errorMessage ?? "No usage snapshot yet")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(width: 430)
        .background(Color(red: 0.08, green: 0.09, blue: 0.11))
        .foregroundStyle(.white)
        .sheet(isPresented: $showingSettings) {
            SettingsView(state: state)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Claude Code Usage")
                    .font(.system(size: 26, weight: .bold))
                Text(statusText)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(statusColor)
            }
            Spacer()
            Button {
                state.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
            }
        }
    }

    private var statusText: String {
        guard let status = state.snapshot?.status else { return "Loading local logs" }
        switch status {
        case .operational: return "Local Logs Available"
        case .noLogsFound: return "No Logs Found"
        case .noTokenRecords: return "No Token Records"
        case .partialWarnings: return "Parsed With Warnings"
        case .failed(let message): return message
        }
    }

    private var statusColor: Color {
        switch state.snapshot?.status {
        case .operational, .partialWarnings: return .green
        case .noLogsFound, .noTokenRecords, .failed, nil: return .orange
        }
    }
}
```

- [ ] **Step 4: Create settings placeholder**

Create `Sources/ClaudeUsageApp/Views/SettingsView.swift`:

```swift
import SwiftUI

struct SettingsView: View {
    var state: AppState

    var body: some View {
        Form {
            TextField("Log directory", text: Binding(
                get: { state.config.logDirectory.path },
                set: { state.config.logDirectory = URL(fileURLWithPath: $0) }
            ))
            TextField("Session token limit", value: Binding(
                get: { state.config.sessionTokenLimit },
                set: { state.config.sessionTokenLimit = $0 }
            ), format: .number)
            TextField("Weekly token limit", value: Binding(
                get: { state.config.weeklyTokenLimit },
                set: { state.config.weeklyTokenLimit = $0 }
            ), format: .number)
        }
        .padding()
        .frame(width: 420)
    }
}
```

- [ ] **Step 5: Build**

Run: `swift build`

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/ClaudeUsageApp/Views
git commit -m "feat: add usage popover views"
```

### Task 8: Wire Status Item and Popover

**Files:**
- Modify: `Sources/ClaudeUsageApp/AppDelegate.swift`

- [ ] **Step 1: Replace minimal app delegate**

Modify `Sources/ClaudeUsageApp/AppDelegate.swift`:

```swift
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private let state = AppState()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        configureStatusItem()
        configurePopover()
        refreshAndRender()
        startRefreshTimer()
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: 64)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        statusItem = item
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 430, height: 420)
        popover.contentViewController = NSHostingController(rootView: UsagePopoverView(state: state))
    }

    private func startRefreshTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: state.config.refreshIntervalSeconds, repeats: true) { [weak self] _ in
            self?.refreshAndRender()
        }
    }

    private func refreshAndRender() {
        state.refresh()
        statusItem?.button?.image = StatusBarIconRenderer.image(snapshot: state.snapshot)
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            refreshAndRender()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build`

Expected: PASS.

- [ ] **Step 3: Run app manually**

Run: `swift run ClaudeUsageApp`

Expected: process starts and a menu bar item with two small progress bars appears. Click it and confirm the popover opens.

- [ ] **Step 4: Stop the running app**

Use `Ctrl-C` in the terminal running `swift run ClaudeUsageApp`.

- [ ] **Step 5: Commit**

```bash
git add Sources/ClaudeUsageApp/AppDelegate.swift
git commit -m "feat: wire menu bar popover"
```

## Chunk 5: Polish, Persistence, and Documentation

### Task 9: Add UserDefaults Persistence

**Files:**
- Create: `Sources/ClaudeUsageApp/ConfigStore.swift`
- Modify: `Sources/ClaudeUsageApp/AppState.swift`
- Modify: `Sources/ClaudeUsageApp/Views/SettingsView.swift`

- [ ] **Step 1: Add config store**

Create `Sources/ClaudeUsageApp/ConfigStore.swift`:

```swift
import Foundation
import UsageCore

struct ConfigStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> UsageConfig {
        var config = UsageConfig.defaults()
        if let path = defaults.string(forKey: "logDirectory"), !path.isEmpty {
            config.logDirectory = URL(fileURLWithPath: path)
        }
        let sessionLimit = defaults.integer(forKey: "sessionTokenLimit")
        if sessionLimit > 0 { config.sessionTokenLimit = sessionLimit }
        let weeklyLimit = defaults.integer(forKey: "weeklyTokenLimit")
        if weeklyLimit > 0 { config.weeklyTokenLimit = weeklyLimit }
        return config
    }

    func save(_ config: UsageConfig) {
        defaults.set(config.logDirectory.path, forKey: "logDirectory")
        defaults.set(config.sessionTokenLimit, forKey: "sessionTokenLimit")
        defaults.set(config.weeklyTokenLimit, forKey: "weeklyTokenLimit")
    }
}
```

- [ ] **Step 2: Use store in app state**

Modify `AppState` so it creates `private let configStore = ConfigStore()`, initializes `config` from `configStore.load()`, and adds:

```swift
func saveConfigAndRefresh() {
    configStore.save(config)
    refresh()
}
```

- [ ] **Step 3: Add save action in settings**

Modify `SettingsView` to include:

```swift
Button("Save") {
    state.saveConfigAndRefresh()
}
```

- [ ] **Step 4: Build**

Run: `swift build`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/ClaudeUsageApp
git commit -m "feat: persist usage settings"
```

### Task 10: Add README and Final Verification

**Files:**
- Create: `README.md`
- Modify if needed: `.gitignore`

- [ ] **Step 1: Create README**

Create `README.md`:

```markdown
# Claude Usage

Native macOS menu bar utility for local Claude Code usage.

## Build

```bash
swift build
```

## Test

```bash
swift test
```

## Run

```bash
swift run ClaudeUsageApp
```

The app reads Claude Code JSONL logs from `~/.claude` by default. Percentages are estimates based on locally configured token limits.
```

- [ ] **Step 2: Run all tests**

Run: `swift test`

Expected: PASS.

- [ ] **Step 3: Build app**

Run: `swift build`

Expected: PASS.

- [ ] **Step 4: Launch app**

Run: `swift run ClaudeUsageApp`

Expected: app launches and a menu bar item appears. Click it to verify the popover renders current local usage or a clear empty/error state.

- [ ] **Step 5: Stop app**

Use `Ctrl-C`.

- [ ] **Step 6: Check git status**

Run: `git status --short`

Expected: only intended files changed.

- [ ] **Step 7: Commit**

```bash
git add README.md .gitignore
git commit -m "docs: add usage app instructions"
```

## Verification Checklist

- [ ] `swift test` passes.
- [ ] `swift build` passes.
- [ ] `swift run ClaudeUsageApp` launches without crashing.
- [ ] Menu bar item appears.
- [ ] Popover opens when clicking the menu bar item.
- [ ] Missing logs show `No Logs Found`.
- [ ] Fixture logs produce nonzero weekly usage in tests.
- [ ] Percentages are derived from configured local limits, not claimed as official Claude quota.

## Known Follow-Ups

- Replace `CC` text status item with a custom SwiftUI-rendered menu bar image if the first functional build is stable.
- Add a settings gear button in the popover header that opens `SettingsView`.
- Add incremental file reading if parsing all JSONL files is too slow on large `~/.claude` directories.
- Add a small model breakdown list below the weekly card.
