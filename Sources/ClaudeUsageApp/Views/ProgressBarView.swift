import SwiftUI

struct ProgressBarView: View {
    let percent: Int?
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * CGFloat(min(Double(percent ?? 0), 100) / 100.0))
            }
        }
        .frame(height: 10)
    }
}
