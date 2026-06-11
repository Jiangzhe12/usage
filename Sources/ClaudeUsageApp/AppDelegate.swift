import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private let state = AppState()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        configureStatusItem()
        configurePopover()
        refreshAndRender()
        startRefreshTimer()
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: 64)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        statusItem = item
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 430, height: 420)
        popover.contentViewController = NSHostingController(rootView: UsagePopoverView(state: state))
    }

    private func startRefreshTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: state.config.refreshIntervalSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAndRender()
            }
        }
    }

    private func refreshAndRender() {
        state.refresh()
        statusItem?.button?.image = StatusBarIconRenderer.image(snapshot: state.snapshot)
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button else { return }

        if popover.isShown {
            popover.performClose(nil)
        } else {
            refreshAndRender()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}
