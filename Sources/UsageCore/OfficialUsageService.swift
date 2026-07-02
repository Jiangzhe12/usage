import Foundation

public enum OfficialUsageServiceError: Error, LocalizedError {
    case invalidResponse
    case missingRateLimitHeaders(statusCode: Int)
    case requestFailed(statusCode: Int, endpoint: String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The usage API returned an invalid response."
        case .missingRateLimitHeaders(let statusCode):
            return "The usage API response did not include 5-hour rate limit headers. Status: \(statusCode)."
        case .requestFailed(let statusCode, let endpoint):
            return "The usage API request failed. Status: \(statusCode). Endpoint: \(endpoint)."
        }
    }
}

public struct OfficialUsageService {
    private static let cachedClaudeAIOrganizationIDKey = "ClaudeUsage.claudeAIOrganizationID"

    private let sessionKeyProvider: ClaudeSessionKeyProvider
    private let credentialProvider: ClaudeCodeCredentialProvider
    private let parser: OfficialUsageParser
    private let session: URLSession

    public init(
        sessionKeyProvider: ClaudeSessionKeyProvider = ClaudeSessionKeyProvider(),
        credentialProvider: ClaudeCodeCredentialProvider = ClaudeCodeCredentialProvider(),
        parser: OfficialUsageParser = OfficialUsageParser(),
        session: URLSession = .shared
    ) {
        self.sessionKeyProvider = sessionKeyProvider
        self.credentialProvider = credentialProvider
        self.parser = parser
        self.session = session
    }

    public func fetchSessionUsage(now: Date = Date()) async throws -> OfficialUsage {
        var claudeAISessionError: Error?
        if let sessionKey = sessionKeyProvider.sessionKey() {
            do {
                return try await fetchClaudeAIUsage(sessionKey: sessionKey, now: now)
            } catch {
                claudeAISessionError = error
            }
        }

        do {
            return try await fetchCLIOAuthUsage(now: now)
        } catch {
            throw claudeAISessionError ?? error
        }
    }

    private func fetchClaudeAIUsage(sessionKey: String, now: Date) async throws -> OfficialUsage {
        if let cachedOrganizationID = UserDefaults.standard.string(forKey: Self.cachedClaudeAIOrganizationIDKey) {
            do {
                return try await fetchClaudeAIUsage(
                    sessionKey: sessionKey,
                    organizationID: cachedOrganizationID,
                    now: now
                )
            } catch OfficialUsageServiceError.requestFailed(let statusCode, _) where [401, 403, 404].contains(statusCode) {
                UserDefaults.standard.removeObject(forKey: Self.cachedClaudeAIOrganizationIDKey)
            }
        }

        let organizationID = try await fetchClaudeAIOrganizationID(sessionKey: sessionKey)
        UserDefaults.standard.set(organizationID, forKey: Self.cachedClaudeAIOrganizationIDKey)
        return try await fetchClaudeAIUsage(sessionKey: sessionKey, organizationID: organizationID, now: now)
    }

    private func fetchClaudeAIOrganizationID(sessionKey: String) async throws -> String {
        let endpoint = "/organizations"
        let data = try await performClaudeAIGet(endpoint: endpoint, sessionKey: sessionKey)
        guard let organizations = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let first = organizations.first,
              let organizationID = (first["uuid"] as? String) ?? (first["id"] as? String),
              !organizationID.isEmpty
        else {
            throw OfficialUsageServiceError.invalidResponse
        }
        return organizationID
    }

    private func fetchClaudeAIUsage(
        sessionKey: String,
        organizationID: String,
        now: Date
    ) async throws -> OfficialUsage {
        let data = try await performClaudeAIGet(
            endpoint: "/organizations/\(organizationID)/usage",
            sessionKey: sessionKey
        )
        let usage = try parser.parseWebUsageJSON(data, now: now)
        guard usage.percent != nil else {
            throw OfficialUsageServiceError.invalidResponse
        }
        return usage
    }

    private func performClaudeAIGet(endpoint: String, sessionKey: String) async throws -> Data {
        guard let url = URL(string: "https://claude.ai/api\(endpoint)") else {
            throw OfficialUsageServiceError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("sessionKey=\(sessionKey)", forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("https://claude.ai", forHTTPHeaderField: "Referer")
        request.setValue("https://claude.ai", forHTTPHeaderField: "Origin")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OfficialUsageServiceError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw OfficialUsageServiceError.requestFailed(statusCode: httpResponse.statusCode, endpoint: endpoint)
        }
        return data
    }

    private func fetchCLIOAuthUsage(now: Date) async throws -> OfficialUsage {
        let accessToken = try credentialProvider.accessToken(now: now)
        let request = try oauthUsageProbeRequest(accessToken: accessToken)
        let (_, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw OfficialUsageServiceError.invalidResponse
        }

        let usage = parser.parseRateLimitHeaders(httpResponse.allHeaderFields, now: now)
        if usage.percent != nil {
            return usage
        }

        if (200..<300).contains(httpResponse.statusCode) {
            throw OfficialUsageServiceError.missingRateLimitHeaders(statusCode: httpResponse.statusCode)
        }

        throw OfficialUsageServiceError.requestFailed(statusCode: httpResponse.statusCode, endpoint: "/v1/messages")
    }

    private func oauthUsageProbeRequest(accessToken: String) throws -> URLRequest {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw OfficialUsageServiceError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("claude-code/2.1.5", forHTTPHeaderField: "User-Agent")

        let body: [String: Any] = [
            "model": "claude-haiku-4-5-20251001",
            "max_tokens": 1,
            "messages": [
                ["role": "user", "content": "hi"]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }
}
