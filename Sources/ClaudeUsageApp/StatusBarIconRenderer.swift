import AppKit
import UsageCore

struct StatusBarIconRenderer {
    static func image(snapshot: UsageSnapshot?) -> NSImage {
        let image = NSImage(size: NSSize(width: 58, height: 18))
        image.lockFocus()
        drawBar(x: 4, y: 10, percent: snapshot?.weekly.percent, color: .systemGreen)
        drawBar(x: 32, y: 10, percent: snapshot?.session.percent, color: .systemOrange)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    private static func drawBar(x: CGFloat, y: CGFloat, percent: Int?, color: NSColor) {
        let background = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 22, height: 6), xRadius: 3, yRadius: 3)
        NSColor.separatorColor.withAlphaComponent(0.45).setFill()
        background.fill()

        let clamped = max(0, min(percent ?? 0, 100))
        let foregroundWidth = 22 * CGFloat(clamped) / 100
        guard foregroundWidth > 0 else { return }

        let foreground = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: foregroundWidth, height: 6), xRadius: 3, yRadius: 3)
        color.setFill()
        foreground.fill()
    }
}
