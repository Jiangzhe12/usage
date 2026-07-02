import Foundation

public enum ClaudeCodeCredentialError: Error, LocalizedError {
    case missingAccessToken

    public var errorDescription: String? {
        switch self {
        case .missingAccessToken:
            return "No Claude Code OAuth access token was found."
        }
    }
}

public struct ClaudeCodeCredentialProvider {
    private static let resolvedServiceNameKey = "ClaudeUsage.resolvedCredentialServiceName"
    private static let discoveryAttemptedKey = "ClaudeUsage.credentialDiscoveryAttempted"

    private let fileManager: FileManager
    private let parser: ClaudeCodeCredentialParser
    private let credentialDirectory: URL
    private let allowsKeychainLookup: Bool

    public init(
        fileManager: FileManager = .default,
        parser: ClaudeCodeCredentialParser = ClaudeCodeCredentialParser(),
        credentialDirectory: URL? = nil,
        allowsKeychainLookup: Bool = true
    ) {
        self.fileManager = fileManager
        self.parser = parser
        self.credentialDirectory = credentialDirectory
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        self.allowsKeychainLookup = allowsKeychainLookup
    }

    public func accessToken(now: Date = Date()) throws -> String {
        for candidate in credentialCandidates() {
            if !parser.isExpired(candidate.json, now: now), let token = parser.accessToken(from: candidate.json) {
                return token
            }
        }

        throw ClaudeCodeCredentialError.missingAccessToken
    }

    private struct CredentialCandidate {
        let json: String
    }

    private func credentialCandidates() -> [CredentialCandidate] {
        var candidates: [CredentialCandidate] = []
        for file in credentialFiles() {
            if let json = readFile(file) {
                candidates.append(CredentialCandidate(json: json))
            }
        }

        if allowsKeychainLookup, let keychainCandidate = readKeychainCredentials() {
            candidates.append(keychainCandidate)
        }

        return candidates
    }

    private func credentialFiles() -> [URL] {
        return [
            credentialDirectory.appendingPathComponent(".credentials.json"),
            credentialDirectory.appendingPathComponent("credentials.json")
        ]
    }

    private func readFile(_ url: URL) -> String? {
        guard fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return nil
        }
        return text
    }

    private func readKeychainCredentials() -> CredentialCandidate? {
        if let cachedServiceName = UserDefaults.standard.string(forKey: Self.resolvedServiceNameKey),
           let value = keychainValue(serviceName: cachedServiceName) {
            return CredentialCandidate(json: value)
        }

        let legacyServiceName = "Claude Code-credentials"
        if let value = keychainValue(serviceName: legacyServiceName) {
            UserDefaults.standard.set(legacyServiceName, forKey: Self.resolvedServiceNameKey)
            return CredentialCandidate(json: value)
        }

        guard !UserDefaults.standard.bool(forKey: Self.discoveryAttemptedKey) else {
            return nil
        }

        UserDefaults.standard.set(true, forKey: Self.discoveryAttemptedKey)
        if let discoveredServiceName = discoverHashedServiceName(),
           let value = keychainValue(serviceName: discoveredServiceName) {
            UserDefaults.standard.set(discoveredServiceName, forKey: Self.resolvedServiceNameKey)
            return CredentialCandidate(json: value)
        }

        return nil
    }

    private func keychainValue(serviceName: String) -> String? {
        runSecurity(arguments: [
            "find-generic-password",
            "-s", serviceName,
            "-a", NSUserName(),
            "-w"
        ], timeout: 3)
    }

    private func discoverHashedServiceName() -> String? {
        guard let output = runSecurity(arguments: ["dump-keychain"], timeout: 5) else {
            return nil
        }

        let prefix = "Claude Code-credentials-"
        for line in output.components(separatedBy: .newlines) where line.contains("\"svce\"") && line.contains(prefix) {
            guard let equalsRange = line.range(of: "=\""),
                  let endQuoteRange = line.range(of: "\"", range: equalsRange.upperBound..<line.endIndex)
            else {
                continue
            }

            let name = String(line[equalsRange.upperBound..<endQuoteRange.lowerBound])
            if name.hasPrefix(prefix) {
                return name
            }
        }

        return nil
    }

    private func runSecurity(arguments: [String], timeout: TimeInterval) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return nil
        }

        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            process.waitUntilExit()
            group.leave()
        }

        if group.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = group.wait(timeout: .now() + 0.25)
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            return nil
        }

        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }
}
