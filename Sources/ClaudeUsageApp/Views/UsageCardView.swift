import SwiftUI
import UsageCore

struct UsageCardView: View {
    let title: String
    let subtitle: String
    let bucket: UsageBucket
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 24, weight: .bold))
                    Text(subtitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(bucket.percent.map { "\($0)%" } ?? "--")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(color)
            }

            ProgressBarView(percent: bucket.percent, color: color)

            Text("Resets \(bucket.resetAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08)))
    }
}
