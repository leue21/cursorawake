import AppKit

// Both icons use a 20 × 18 point grid with the origin at the upper left.
enum PointerMark {
    static let size = CGSize(width: 20, height: 18)

    static func outline() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 2.4, y: 2.4))
        path.addQuadCurve(to: CGPoint(x: 3.4, y: 1.55), control: CGPoint(x: 2.2, y: 1))
        path.addLine(to: CGPoint(x: 14.35, y: 9.45))
        path.addQuadCurve(to: CGPoint(x: 14, y: 10.65), control: CGPoint(x: 15.3, y: 10.45))
        path.addLine(to: CGPoint(x: 9.85, y: 10.85))
        path.addLine(to: CGPoint(x: 12.1, y: 15.2))
        path.addQuadCurve(to: CGPoint(x: 11.8, y: 16.1), control: CGPoint(x: 12.45, y: 15.85))
        path.addLine(to: CGPoint(x: 10.1, y: 16.95))
        path.addQuadCurve(to: CGPoint(x: 9.2, y: 16.6), control: CGPoint(x: 9.45, y: 17.25))
        path.addLine(to: CGPoint(x: 7, y: 12.2))
        path.addLine(to: CGPoint(x: 4.3, y: 15.25))
        path.addQuadCurve(to: CGPoint(x: 3.1, y: 14.8), control: CGPoint(x: 3.1, y: 16.25))
        path.closeSubpath()
        return path
    }

    static func rays() -> CGPath {
        let path = CGMutablePath()
        for degrees in [-78.0, -42.0, -6.0] {
            let angle = degrees * .pi / 180
            func point(_ radius: Double) -> CGPoint {
                CGPoint(x: 10.8 + radius * cos(angle), y: 6.6 + radius * sin(angle))
            }
            path.move(to: point(3.8))
            path.addLine(to: point(6))
        }
        return path
    }
}

enum MenuGlyph: CaseIterable {
    case idle, active, paused, error

    func image() -> NSImage {
        let image = NSImage(size: PointerMark.size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setLineWidth(1.5)
            context.setFillColor(NSColor.black.cgColor)
            context.setStrokeColor(NSColor.black.cgColor)
            if self == .idle { context.translateBy(x: 1.5, y: -0.25) }
            context.addPath(PointerMark.outline())
            context.drawPath(using: self == .idle ? .stroke : .fill)
            switch self {
            case .idle: break
            case .active:
                context.addPath(PointerMark.rays())
                context.strokePath()
            case .paused:
                for x in [13, 16.5] {
                    context.setLineWidth(2)
                    context.move(to: CGPoint(x: x, y: 1.5))
                    context.addLine(to: CGPoint(x: x, y: 5.5))
                    context.strokePath()
                }
            case .error:
                context.setLineWidth(2)
                context.move(to: CGPoint(x: 16.5, y: 1.5))
                context.addLine(to: CGPoint(x: 16.5, y: 4.5))
                context.strokePath()
                context.fillEllipse(in: CGRect(x: 15.5, y: 6, width: 2, height: 2))
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
