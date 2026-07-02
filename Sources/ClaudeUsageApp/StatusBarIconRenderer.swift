import AppKit
import UsageCore

struct StatusBarIconRenderer {
    private enum Layout {
        static let height: CGFloat = 22
        static let ringCenter = NSPoint(x: 12, y: 11)
        static let ringRadius: CGFloat = 7.4
        static let ringLineWidth: CGFloat = 2.2
        static let ringGlowLineWidth: CGFloat = 5.2
        static let textX: CGFloat = 27
        static let textY: CGFloat = 3
        static let resetSpacing: CGFloat = 4
        static let trailingPadding: CGFloat = 5
    }

    static func image(usage: OfficialUsage, isRefreshing: Bool) -> NSImage {
        let parts = UsageDisplayFormatter().parts(for: usage)
        let baseColor = color(for: UsageProgressLevel.level(for: usage.percent))
        let percentAttributes = labelAttributes(color: baseColor, alpha: 0.92, weight: .medium)
        let resetAttributes = labelAttributes(color: baseColor, alpha: 0.66, weight: .regular)
        let percentWidth = ceil((parts.percentText as NSString).size(withAttributes: percentAttributes).width)
        let resetWidth = parts.resetTimeText.map {
            ceil(($0 as NSString).size(withAttributes: resetAttributes).width) + Layout.resetSpacing
        } ?? 0
        let width = Layout.textX + percentWidth + resetWidth + Layout.trailingPadding
        let image = NSImage(size: NSSize(width: ceil(width), height: Layout.height))
        image.lockFocus()

        let percent = usage.percent
        drawRing(percent: percent, isRefreshing: isRefreshing, color: baseColor)
        drawLabel(parts, color: baseColor)

        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    private static func color(for level: UsageProgressLevel) -> NSColor {
        switch level {
        case .unavailable:
            return .secondaryLabelColor
        case .low:
            return NSColor(calibratedRed: 0.33, green: 0.82, blue: 0.43, alpha: 1)
        case .elevated:
            return NSColor(calibratedRed: 1, green: 0.66, blue: 0.28, alpha: 1)
        case .high:
            return NSColor(calibratedRed: 1, green: 0.36, blue: 0.38, alpha: 1)
        }
    }

    private static func labelAttributes(
        color: NSColor,
        alpha: CGFloat,
        weight: NSFont.Weight
    ) -> [NSAttributedString.Key: Any] {
        let shadow = NSShadow()
        shadow.shadowColor = color.withAlphaComponent(alpha > 0.8 ? 0.18 : 0.08)
        shadow.shadowBlurRadius = alpha > 0.8 ? 5 : 3
        shadow.shadowOffset = .zero

        return [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: weight),
            .foregroundColor: color.withAlphaComponent(alpha),
            .shadow: shadow
        ]
    }

    private static func drawLabel(_ parts: UsageDisplayParts, color: NSColor) {
        let percentAttributes = labelAttributes(color: color, alpha: 0.92, weight: .medium)
        parts.percentText.draw(at: NSPoint(x: Layout.textX, y: Layout.textY), withAttributes: percentAttributes)

        guard let resetTimeText = parts.resetTimeText else {
            return
        }

        let percentWidth = ceil((parts.percentText as NSString).size(withAttributes: percentAttributes).width)
        let resetAttributes = labelAttributes(color: color, alpha: 0.66, weight: .regular)
        resetTimeText.draw(
            at: NSPoint(x: Layout.textX + percentWidth + Layout.resetSpacing, y: Layout.textY),
            withAttributes: resetAttributes
        )
    }

    private static func drawRing(percent: Int?, isRefreshing: Bool, color: NSColor) {
        let background = NSBezierPath()
        background.appendArc(withCenter: Layout.ringCenter, radius: Layout.ringRadius, startAngle: 0, endAngle: 360)
        background.lineWidth = Layout.ringLineWidth
        background.lineCapStyle = .round
        color.withAlphaComponent(0.10).setStroke()
        background.stroke()

        let value = CGFloat(max(0, min(percent ?? 0, 100))) / 100
        guard value > 0 else { return }

        let startAngle: CGFloat = 90
        let endAngle = startAngle - (360 * value)

        let glow = NSBezierPath()
        glow.appendArc(
            withCenter: Layout.ringCenter,
            radius: Layout.ringRadius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: true
        )
        glow.lineWidth = Layout.ringGlowLineWidth
        glow.lineCapStyle = .round
        color.withAlphaComponent(isRefreshing ? 0.20 : 0.14).setStroke()
        glow.stroke()

        let foreground = NSBezierPath()
        foreground.appendArc(
            withCenter: Layout.ringCenter,
            radius: Layout.ringRadius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: true
        )
        foreground.lineWidth = Layout.ringLineWidth
        foreground.lineCapStyle = .round

        color.withAlphaComponent(isRefreshing ? 0.78 : 0.95).setStroke()
        foreground.stroke()
    }
}
