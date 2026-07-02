import AppKit
import Combine
import UsageCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let state = AppState()
    private var timer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        configureStatusItem()
        observeState()
        refreshUsage()
        startRefreshTimer()
    }

    private func configureStatusItem() {
        let image = StatusBarIconRenderer.image(usage: state.usage, isRefreshing: state.isRefreshing)
        let item = NSStatusBar.system.statusItem(withLength: image.size.width)
        item.button?.image = image
        item.button?.toolTip = "Claude 5-hour usage"
        statusItem = item
    }

    private func startRefreshTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshUsage()
            }
        }
        timer?.tolerance = 5
    }

    private func observeState() {
        Publishers.CombineLatest(state.$usage, state.$isRefreshing)
            .receive(on: RunLoop.main)
            .sink { [weak self] usage, isRefreshing in
                let image = StatusBarIconRenderer.image(usage: usage, isRefreshing: isRefreshing)
                self?.statusItem?.length = image.size.width
                self?.statusItem?.button?.image = image
                self?.statusItem?.button?.toolTip = Self.tooltipText(usage: usage, errorMessage: self?.state.errorMessage)
            }
            .store(in: &cancellables)
    }

    private func refreshUsage() {
        state.refresh()
    }

    private static func tooltipText(usage: OfficialUsage, errorMessage: String?) -> String {
        if let percent = usage.percent {
            if let resetAt = usage.resetAt {
                return "Claude 5-hour usage: \(percent)% - resets \(resetAt.formatted(date: .omitted, time: .shortened))"
            }
            return "Claude 5-hour usage: \(percent)%"
        }

        return errorMessage ?? "Claude 5-hour usage unavailable"
    }
}
