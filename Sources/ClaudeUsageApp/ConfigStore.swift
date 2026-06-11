import Foundation
import UsageCore

struct ConfigStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> UsageConfig {
        var config = UsageConfig.defaults()

        if let path = defaults.string(forKey: "logDirectory"), !path.isEmpty {
            config.logDirectory = URL(fileURLWithPath: path)
        }

        let sessionLimit = defaults.integer(forKey: "sessionTokenLimit")
        if sessionLimit > 0 {
            config.sessionTokenLimit = sessionLimit
        }

        let weeklyLimit = defaults.integer(forKey: "weeklyTokenLimit")
        if weeklyLimit > 0 {
            config.weeklyTokenLimit = weeklyLimit
        }

        return config
    }

    func save(_ config: UsageConfig) {
        defaults.set(config.logDirectory.path, forKey: "logDirectory")
        defaults.set(config.sessionTokenLimit, forKey: "sessionTokenLimit")
        defaults.set(config.weeklyTokenLimit, forKey: "weeklyTokenLimit")
    }
}
