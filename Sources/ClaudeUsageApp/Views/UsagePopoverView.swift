import SwiftUI
import UsageCore

struct UsagePopoverView: View {
    @ObservedObject var state: AppState
    @State private var showingSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider().overlay(Color.white.opacity(0.14))

            if let snapshot = state.snapshot {
                UsageCardView(
                    title: "Session Usage",
                    subtitle: "5-hour rolling window",
                    bucket: snapshot.session,
                    color: .orange
                )
                UsageCardView(
                    title: "All models",
                    subtitle: "Weekly",
                    bucket: snapshot.weekly,
                    color: .green
                )
            } else {
                Text(state.errorMessage ?? "No usage snapshot yet")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(width: 430)
        .background(Color(red: 0.08, green: 0.09, blue: 0.11))
        .foregroundStyle(.white)
        .sheet(isPresented: $showingSettings) {
            SettingsView(state: state)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Claude Code Usage")
                    .font(.system(size: 26, weight: .bold))
                Text(statusText)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(statusColor)
            }

            Spacer()

            Button {
                state.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
            }
            .buttonStyle(.plain)
        }
    }

    private var statusText: String {
        guard let status = state.snapshot?.status else { return "Loading local logs" }

        switch status {
        case .operational:
            return "Local Logs Available"
        case .noLogsFound:
            return "No Logs Found"
        case .noTokenRecords:
            return "No Token Records"
        case .partialWarnings:
            return "Parsed With Warnings"
        case .failed(let message):
            return message
        }
    }

    private var statusColor: Color {
        switch state.snapshot?.status {
        case .operational, .partialWarnings:
            return .green
        case .noLogsFound, .noTokenRecords, .failed, nil:
            return .orange
        }
    }
}
