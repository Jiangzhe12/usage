import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: AppState

    var body: some View {
        Form {
            TextField(
                "Log directory",
                text: Binding(
                    get: { state.config.logDirectory.path },
                    set: { state.config.logDirectory = URL(fileURLWithPath: $0) }
                )
            )
            TextField(
                "Session token limit",
                value: Binding(
                    get: { state.config.sessionTokenLimit },
                    set: { state.config.sessionTokenLimit = $0 }
                ),
                format: .number
            )
            TextField(
                "Weekly token limit",
                value: Binding(
                    get: { state.config.weeklyTokenLimit },
                    set: { state.config.weeklyTokenLimit = $0 }
                ),
                format: .number
            )

            Button("Save") {
                state.saveConfigAndRefresh()
            }
        }
        .padding()
        .frame(width: 420)
    }
}
