import Foundation

public struct OfficialUsageParser {
    public init() {}

    public func parseRateLimitHeaders(_ headers: [AnyHashable: Any], now: Date = Date()) -> OfficialUsage {
        let normalized = Dictionary(uniqueKeysWithValues: headers.compactMap { key, value -> (String, String)? in
            guard let keyText = key as? String else { return nil }
            return (keyText.lowercased(), String(describing: value))
        })

        guard let rawUtilization = doubleValue(normalized["anthropic-ratelimit-unified-5h-utilization"]) else {
            return .unavailable(now: now)
        }

        let resetAt = resetDate(from: normalized["anthropic-ratelimit-unified-5h-reset"])
        let percent = percentValue(fromPercent: rawUtilization * 100, resetAt: resetAt, now: now)
        return OfficialUsage(percent: percent, resetAt: resetAt, updatedAt: now)
    }

    public func parseWebUsageJSON(_ data: Data, now: Date = Date()) throws -> OfficialUsage {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fiveHour = json["five_hour"] as? [String: Any]
        else {
            return .unavailable(now: now)
        }

        let rawUtilization = doubleValue(fiveHour["utilization"])
            ?? doubleValue(fiveHour["utilization_pct"])
            ?? doubleValue(fiveHour["utilization_percent"])

        guard let rawUtilization else {
            return .unavailable(now: now)
        }

        let resetAt = isoDate(from: fiveHour["resets_at"])
            ?? isoDate(from: fiveHour["reset_at"])
        let percent = percentValue(fromPercent: normalizedPercent(rawUtilization), resetAt: resetAt, now: now)
        return OfficialUsage(percent: percent, resetAt: resetAt, updatedAt: now)
    }

    private func normalizedPercent(_ utilization: Double) -> Double {
        utilization <= 1 ? utilization * 100 : utilization
    }

    private func percentValue(fromPercent percent: Double, resetAt: Date?, now: Date) -> Int {
        if let resetAt, resetAt < now {
            return 0
        }

        return max(0, Int(percent.rounded()))
    }

    private func resetDate(from value: String?) -> Date? {
        guard let number = doubleValue(value) else { return nil }
        let seconds = number > 1_000_000_000_000 ? number / 1_000 : number
        return Date(timeIntervalSince1970: seconds)
    }

    private func isoDate(from value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: text) {
            return date
        }
        return ISO8601DateFormatter().date(from: text)
    }

    private func doubleValue(_ value: Any?) -> Double? {
        switch value {
        case let number as Double:
            return number
        case let number as Int:
            return Double(number)
        case let text as String:
            return Double(text)
        default:
            return nil
        }
    }
}
