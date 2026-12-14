import SwiftUI

struct Daylight: Equatable {
    var phase: Double
    var warmth: Double = 0
    var drift: Double = 0

    static func timed(remaining: Double, duration: Double) -> Self {
        let phase = min(1, max(0, 1 - remaining / duration))
        // Keep sunrise and midday distinct even for sessions shorter than five minutes.
        let sunset = min(300, duration * 0.25)
        return Self(phase: phase, warmth: max(0, min(1, 1 - remaining / sunset)))
    }

    static let midday = Daylight(phase: 0.5)
}

private struct SkyColors {
    let time: Double
    let top, horizon, far, middle, near: Int

    static let stops = [
        SkyColors(time: 0, top: 0x66539d, horizon: 0xffab66, far: 0xa45876, middle: 0x583f76, near: 0x20244c),
        SkyColors(
            time: 0.25, top: 0x5b94dc, horizon: 0xffe9b6, far: 0x8495b9, middle: 0x4d6f99, near: 0x243957),
        SkyColors(
            time: 0.5, top: 0x1778ca, horizon: 0xa2e8fb, far: 0x599bb8, middle: 0x306b93, near: 0x193754),
        SkyColors(
            time: 0.75, top: 0x97639b, horizon: 0xffbd54, far: 0xc37463, middle: 0x814568, near: 0x3a2854),
        SkyColors(
            time: 0.9, top: 0x443077, horizon: 0xff6185, far: 0x8f427f, middle: 0x533571, near: 0x25204c),
        SkyColors(time: 1, top: 0x101536, horizon: 0x565292, far: 0x383663, middle: 0x24264e, near: 0x111734),
    ]

    static func color(_ key: KeyPath<Self, Int>, at phase: Double) -> Color {
        let index = stops.firstIndex { $0.time >= phase } ?? stops.count - 1
        let a = stops[max(0, index - 1)]
        let b = stops[index]
        let t = a.time == b.time ? 0 : (phase - a.time) / (b.time - a.time)
        func component(_ shift: Int) -> Double {
            let x = Double((a[keyPath: key] >> shift) & 255)
            let y = Double((b[keyPath: key] >> shift) & 255)
            return (x + (y - x) * t) / 255
        }
        return Color(red: component(16), green: component(8), blue: component(0))
    }
}

struct Horizon: View, Animatable {
    var light: Daylight
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(light.phase, .init(light.warmth, light.drift)) }
        set {
            light = Daylight(
                phase: newValue.first, warmth: newValue.second.first, drift: newValue.second.second)
        }
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let p = light.phase
            let bounds = Path(CGRect(origin: .zero, size: size))
            let night = min(1, max(0, (p - 0.87) / 0.13))
            let arc = sin(p * .pi / 0.93)
            let sun = CGPoint(
                x: w * (0.645 + 0.275 * max(0, p)), y: h * (0.56 - 0.34 * arc + max(0, p - 0.9) * 1.65))
            func color(_ key: KeyPath<SkyColors, Int>) -> Color { SkyColors.color(key, at: p) }
            context.fill(
                bounds,
                with: .linearGradient(
                    Gradient(colors: [color(\.top), color(\.horizon)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.72)))
            let glow = min(1, max(0, 1 - arc * 0.92)) * (1 - night)
            context.fill(
                bounds,
                with: .radialGradient(
                    Gradient(colors: [
                        .yellow.opacity(glow),
                        .orange.opacity(min(1, glow * 0.8 + light.warmth * (1 - night))), .clear,
                    ]),
                    center: sun, startRadius: 5, endRadius: w * 0.37))

            for i in 1...62 {
                let x = CGFloat(i * 137 % 397) / 397 * w
                let y = CGFloat(i * i * 13 % 97) / 160 * h
                let d: CGFloat = i.isMultiple(of: 5) ? 2 : 1
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
                    with: .color(.white.opacity(night * 0.85)))
            }

            let radius = h * 0.165
            context.fill(
                Path(
                    ellipseIn: CGRect(
                        x: sun.x - radius, y: sun.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Color(red: 1, green: 0.98, blue: 0.84).opacity(1 - night)))
            if night > 0 {
                let moon = CGRect(x: w * 0.72, y: h * (0.63 - 0.47 * night), width: 28, height: 28)
                context.drawLayer { layer in
                    layer.fill(Path(ellipseIn: moon), with: .color(.white.opacity(night)))
                    layer.blendMode = .destinationOut
                    layer.fill(Path(ellipseIn: moon.offsetBy(dx: 8, dy: -5)), with: .color(.white))
                }
            }
            for i in 0..<4 {
                let x =
                    (light.drift * (0.7 + Double(i) * 0.19) + Double(i) * 91 + 35).truncatingRemainder(
                        dividingBy: w + 68) - 55
                let y = h * [0.12, 0.34, 0.41, 0.16][i]
                var cloud = Path()
                cloud.addEllipse(in: CGRect(x: x, y: y, width: 48, height: 4))
                cloud.addEllipse(in: CGRect(x: x + 9, y: y - 3, width: 24, height: 7))
                cloud.addEllipse(in: CGRect(x: x + 25, y: y - 1, width: 13, height: 5))
                context.fill(cloud, with: .color(.white.opacity(0.24 * (1 - night))))
            }
            func ridge(_ heights: [CGFloat], _ tint: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for (i, height) in heights.enumerated() {
                    path.addLine(to: CGPoint(x: CGFloat(i) * w / CGFloat(heights.count - 1), y: h * height))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                context.fill(path, with: .color(tint))
            }
            ridge(
                [0.8, 0.77, 0.67, 0.73, 0.54, 0.59, 0.42, 0.57, 0.64, 0.65, 0.52, 0.58, 0.45], color(\.far))
            ridge([0.65, 0.72, 0.77, 0.81, 0.72, 0.56, 0.67, 0.7, 0.77, 0.71, 0.61, 0.58], color(\.middle))
            ridge([0.8, 0.79, 0.89, 0.88, 0.83, 0.8, 0.86, 0.78, 0.74, 0.63], color(\.near))
            let shade = Color(red: 0.08, green: 0.11, blue: 0.25)
            context.fill(
                bounds,
                with: .linearGradient(
                    Gradient(colors: [shade, shade.opacity(0.82), .clear]),
                    startPoint: .zero, endPoint: CGPoint(x: w * 0.69, y: 0)))
        }.accessibilityHidden(true)
    }
}
