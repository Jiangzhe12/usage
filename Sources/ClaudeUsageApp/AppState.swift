import Foundation
import UsageCore

@MainActor
final class AppState: ObservableObject {
    @Published var usage: OfficialUsage = .unavailable()
    @Published var errorMessage: String?
    @Published var isRefreshing = false

    private var refreshTask: Task<Void, Never>?

    init() {}

    func refresh() {
        refreshTask?.cancel()
        isRefreshing = true

        refreshTask = Task {
            let result = await Task.detached(priority: .utility) { () async -> Result<OfficialUsage, Error> in
                do {
                    return .success(try await OfficialUsageService().fetchSessionUsage())
                } catch {
                    return .failure(error)
                }
            }.value

            guard !Task.isCancelled else { return }

            switch result {
            case .success(let usage):
                self.usage = usage
                self.errorMessage = nil
            case .failure(let error):
                self.usage = .unavailable()
                self.errorMessage = error.localizedDescription
            }
            self.isRefreshing = false
        }
    }

    deinit {
        refreshTask?.cancel()
    }
}
