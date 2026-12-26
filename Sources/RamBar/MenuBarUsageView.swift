import AppKit

/// Custom-drawn menu-bar item: a small capsule progress bar plus a percentage,
/// tinted by the kernel's memory-pressure level (green / amber / red).
final class MenuBarUsageView: NSView {

    var onClick: (() -> Void)?
    /// Supplies the right-click / control-click context menu (built lazily).
    var contextMenuProvider: (() -> NSMenu)?

    var fraction: Double = 0 { didSet { needsDisplay = true } }
    var pressureLevel: Int32 = 1 { didSet { needsDisplay = true } }
    var percentLabel: String = "" { didSet { needsDisplay = true } }

    private let barWidth: CGFloat = 30
    private let barHeight: CGFloat = 7
    private let textGap: CGFloat = 5

    private var font: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
    }

    // AppKit routes right-clicks to rightMouseDown, NOT mouseDown — so the
    // context menu must hook these entry points (plus menu(for:) as the
    // standard AppKit context-menu backstop for control-click gestures).

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control),
           let menu = contextMenuProvider?() {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
            return
        }
        onClick?()
    }

    override func rightMouseDown(with event: NSEvent) {
        dlog("rambar: rightMouseDown received")
        guard let menu = contextMenuProvider?() else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        dlog("rambar: menu(for:) received")
        return contextMenuProvider?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let midY = bounds.midY

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
        ]
        let text = percentLabel as NSString
        let textSize = text.size(withAttributes: attrs)

        // Right-align the whole widget inside the status item.
        let totalWidth = barWidth + textGap + textSize.width
        var x = bounds.maxX - totalWidth
        if x < 0 { x = 0 }

        // Track (background capsule)
        let trackRect = NSRect(x: x, y: midY - barHeight / 2, width: barWidth, height: barHeight)
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: barHeight / 2, yRadius: barHeight / 2)
        NSColor.quaternaryLabelColor.setFill()
        trackPath.fill()

        // Fill (usage), never thinner than the capsule so it stays visible at low usage
        let clamped = CGFloat(max(0, min(1, fraction)))
        let fillWidth = max(barHeight, barWidth * clamped)
        let fillRect = NSRect(x: x, y: midY - barHeight / 2, width: fillWidth, height: barHeight)
        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: barHeight / 2, yRadius: barHeight / 2)
        pressureColor.setFill()
        fillPath.fill()

        // Percentage text
        x += barWidth + textGap
        text.draw(at: NSPoint(x: x, y: midY - textSize.height / 2), withAttributes: attrs)
    }

    private var pressureColor: NSColor {
        switch pressureLevel {
        case 4: return .systemRed
        case 2, 3: return .systemYellow
        default: return .systemGreen
        }
    }
}
