import Foundation

public struct OfficialUsage: Equatable, Sendable {
    public var percent: Int?
    public var resetAt: Date?
    public var updatedAt: Date

    public init(percent: Int?, resetAt: Date?, updatedAt: Date = Date()) {
        self.percent = percent
        self.resetAt = resetAt
        self.updatedAt = updatedAt
    }

    public static func unavailable(now: Date = Date()) -> OfficialUsage {
        OfficialUsage(percent: nil, resetAt: nil, updatedAt: now)
    }
}
