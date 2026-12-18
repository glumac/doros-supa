import AppKit
import DorosCore

@MainActor
enum Tomato {
    static func draw(_ kind: TrayDisplay.Image) -> NSImage? {
        if kind == .idle { return NSImage(named: "trayTomato") }
        let image = NSImage(size: NSSize(width: 22, height: 22), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            if case .tomato(_, true) = kind { context.setAlpha(0.55) }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            NSColor(srgbRed: 0.90, green: 0.22, blue: 0.21, alpha: 1).setFill()
            context.fillEllipse(in: CGRect(x: 0.6, y: 3.1, width: 20.8, height: 18.6))
            NSColor(srgbRed: 0.26, green: 0.63, blue: 0.28, alpha: 1).setFill()
            context.fill(CGRect(x: 10.4, y: 0.3, width: 1.2, height: 3.2))
            context.addLines(between: [(11,4.3),(8.3,2.2),(9.2,4),(6.2,3.8),(8.7,5.2),(11,4.8),
                                       (13.3,5.2),(15.8,3.8),(12.8,4),(13.7,2.2)].map { CGPoint(x: $0, y: $1) })
            context.fillPath()
            context.endTransparencyLayer()
            context.restoreGState()
            if case .tomato(let text, _) = kind {
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: text.count > 2 ? 9 : 12, weight: .heavy),
                    .foregroundColor: NSColor.white, .strokeColor: NSColor(red: 0.48, green: 0.08, blue: 0.07, alpha: 1),
                    .strokeWidth: -3
                ]
                let size = text.size(withAttributes: attributes)
                text.draw(at: NSPoint(x: (22-size.width)/2, y: 12.5-size.height/2), withAttributes: attributes)
            } else {
                NSColor(srgbRed: 0.18, green: 0.62, blue: 0.29, alpha: 1).setFill()
                NSColor.white.setStroke()
                context.addEllipse(in: CGRect(x: 10, y: 10, width: 11.5, height: 11.5))
                context.drawPath(using: .fillStroke)
                context.setLineWidth(1.7)
                context.setLineCap(.round)
                context.addLines(between: [CGPoint(x: 13, y: 16), CGPoint(x: 15, y: 18), CGPoint(x: 18.5, y: 14)])
                context.strokePath()
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
