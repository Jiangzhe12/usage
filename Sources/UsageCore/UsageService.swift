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
                session: UsageBucket(
                    totalTokens: 0,
                    limitTokens: config.sessionTokenLimit,
                    percent: percent(used: 0, limit: config.sessionTokenLimit),
                    resetAt: now.addingTimeInterval(5 * 60 * 60)
                ),
                weekly: UsageBucket(
                    totalTokens: 0,
                    limitTokens: config.weeklyTokenLimit,
                    percent: percent(used: 0, limit: config.weeklyTokenLimit),
                    resetAt: now
                ),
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

    private func percent(used: Int, limit: Int) -> Int? {
        guard limit > 0 else { return nil }
        return Int((Double(used) / Double(limit) * 100).rounded())
    }
}
