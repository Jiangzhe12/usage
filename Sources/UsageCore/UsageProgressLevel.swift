import Foundation

public enum UsageProgressLevel: Equatable, Sendable {
    case unavailable
    case low
    case elevated
    case high

    public static func level(for percent: Int?) -> UsageProgressLevel {
        guard let percent else {
            return .unavailable
        }

        if percent >= 90 {
            return .high
        }

        if percent >= 70 {
            return .elevated
        }

        return .low
    }
}
