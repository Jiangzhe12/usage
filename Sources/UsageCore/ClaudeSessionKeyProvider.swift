import Foundation

public struct ClaudeSessionKeyProvider {
    private let homeDirectory: URL
    private let fileManager: FileManager

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) {
        self.homeDirectory = homeDirectory
        self.fileManager = fileManager
    }

    public func sessionKey() -> String? {
        for url in sessionKeyFiles() {
            guard fileManager.fileExists(atPath: url.path),
                  let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .utf8)
            else {
                continue
            }

            let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                return key
            }
        }

        return nil
    }

    private func sessionKeyFiles() -> [URL] {
        [
            homeDirectory.appendingPathComponent(".claude-session-key"),
            homeDirectory
                .appendingPathComponent(".claude")
                .appendingPathComponent(".claude-session-key")
        ]
    }
}
