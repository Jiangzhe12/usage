import Foundation
import UsageCore

@MainActor
final class AppState: ObservableObject {
    @Published var config: UsageConfig
    @Published var snapshot: UsageSnapshot?
    @Published var errorMessage: String?

    private let configStore: ConfigStore
    private let service = UsageService()

    init(config: UsageConfig? = nil, configStore: ConfigStore = ConfigStore()) {
        self.configStore = configStore
        self.config = config ?? configStore.load()
    }

    func refresh() {
        do {
            snapshot = try service.snapshot(config: config)
            errorMessage = nil
        } catch {
            snapshot = UsageSnapshot(
                status: .failed(error.localizedDescription),
                session: UsageBucket(
                    totalTokens: 0,
                    limitTokens: config.sessionTokenLimit,
                    percent: nil,
                    resetAt: Date().addingTimeInterval(5 * 60 * 60)
                ),
                weekly: UsageBucket(
                    totalTokens: 0,
                    limitTokens: config.weeklyTokenLimit,
                    percent: nil,
                    resetAt: Date()
                ),
                modelBreakdown: [],
                warningCount: 0
            )
            errorMessage = error.localizedDescription
        }
    }

    func saveConfigAndRefresh() {
        configStore.save(config)
        refresh()
    }
}
