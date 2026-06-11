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

    public init(totalTokens: Int, limitTokens: Int, percent: Int?, resetAt: Date) {
        self.totalTokens = totalTokens
        self.limitTokens = limitTokens
        self.percent = percent
        self.resetAt = resetAt
    }
}

public struct ModelUsage: Equatable, Sendable {
    public var model: String
    public var totalTokens: Int

    public init(model: String, totalTokens: Int) {
        self.model = model
        self.totalTokens = totalTokens
    }
}
