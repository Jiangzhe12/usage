import Foundation

public struct UsageDisplayParts: Equatable {
    public let percentText: String
    public let resetTimeText: String?

    public var combinedText: String {
        guard let resetTimeText else {
            return percentText
        }

        return "\(percentText) \(resetTimeText)"
    }
}

public struct UsageDisplayFormatter {
    public init() {}

    public func label(for usage: OfficialUsage, timeZone: TimeZone = .current) -> String {
        parts(for: usage, timeZone: timeZone).combinedText
    }

    public func parts(for usage: OfficialUsage, timeZone: TimeZone = .current) -> UsageDisplayParts {
        guard let percent = usage.percent else {
            return UsageDisplayParts(percentText: "--%", resetTimeText: nil)
        }

        guard percent >= 70, let resetAt = usage.resetAt else {
            return UsageDisplayParts(percentText: "\(percent)%", resetTimeText: nil)
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return UsageDisplayParts(percentText: "\(percent)%", resetTimeText: formatter.string(from: resetAt))
    }
}
