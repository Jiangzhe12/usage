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
