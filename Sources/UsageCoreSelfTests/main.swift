import Foundation
import UsageCore

@discardableResult
func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) -> Bool {
    if actual == expected {
        return true
    }

    FileHandle.standardError.write(Data("FAIL: \(message). Expected \(expected), got \(actual)\n".utf8))
    return false
}

func runUsageEventTests() -> Bool {
    let event = UsageEvent(
        timestamp: Date(timeIntervalSince1970: 100),
        model: "claude-sonnet-4-20250514",
        inputTokens: 10,
        outputTokens: 20,
        cacheCreationInputTokens: 30,
        cacheReadInputTokens: 40,
        sourcePath: "/tmp/sample.jsonl"
    )

    return expectEqual(event.totalTokens, 100, "total tokens includes all token kinds")
}

let results = [
    runUsageEventTests()
]

if results.allSatisfy({ $0 }) {
    print("UsageCoreSelfTests: all tests passed")
} else {
    exit(1)
}
