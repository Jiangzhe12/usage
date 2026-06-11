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
        let sessionTotal = sessionEvents.map(\.totalTokens).reduce(0, +)
        let weeklyTotal = weeklyEvents.map(\.totalTokens).reduce(0, +)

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
                totalTokens: sessionTotal,
                limitTokens: config.sessionTokenLimit,
                percent: percent(used: sessionTotal, limit: config.sessionTokenLimit),
                resetAt: now.addingTimeInterval(5 * 60 * 60)
            ),
            weekly: UsageBucket(
                totalTokens: weeklyTotal,
                limitTokens: config.weeklyTokenLimit,
                percent: percent(used: weeklyTotal, limit: config.weeklyTokenLimit),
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
