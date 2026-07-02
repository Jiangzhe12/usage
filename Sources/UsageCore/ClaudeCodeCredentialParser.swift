import Foundation

public struct ClaudeCodeCredentialParser {
    public init() {}

    public func accessToken(from jsonData: String) -> String? {
        guard let oauth = oauthObject(from: jsonData),
              let token = oauth["accessToken"] as? String,
              !token.isEmpty
        else {
            return nil
        }
        return token
    }

    public func refreshToken(from jsonData: String) -> String? {
        guard let oauth = oauthObject(from: jsonData),
              let token = oauth["refreshToken"] as? String,
              !token.isEmpty
        else {
            return nil
        }
        return token
    }

    public func scopes(from jsonData: String) -> [String] {
        guard let oauth = oauthObject(from: jsonData),
              let scopes = oauth["scopes"] as? [String]
        else {
            return []
        }
        return scopes
    }

    public func isExpired(_ jsonData: String, now: Date = Date()) -> Bool {
        guard let expiryDate = expiryDate(from: jsonData) else {
            return false
        }
        return now > expiryDate
    }

    private func expiryDate(from jsonData: String) -> Date? {
        guard let oauth = oauthObject(from: jsonData),
              let expiresAt = oauth["expiresAt"] as? TimeInterval
        else {
            return nil
        }

        let seconds = expiresAt > 1_000_000_000_000 ? expiresAt / 1_000 : expiresAt
        return Date(timeIntervalSince1970: seconds)
    }

    private func oauthObject(from jsonData: String) -> [String: Any]? {
        guard let data = jsonData.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any]
        else {
            return nil
        }
        return oauth
    }
}
