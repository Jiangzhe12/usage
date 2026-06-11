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
