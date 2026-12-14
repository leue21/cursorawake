import AppKit
import SwiftUI

struct AppIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.52, green: 0.48, blue: 1),
                    Color(red: 0.33, green: 0.28, blue: 0.91),
                    Color(red: 0.22, green: 0.16, blue: 0.68),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { context, _ in
                context.translateBy(x: 11, y: 12)
                context.scaleBy(x: 4.15, y: 4.15)
                context.drawLayer { layer in
                    layer.addFilter(.shadow(color: .black.opacity(0.18), radius: 0.7, y: 0.6))
                    layer.fill(Path(PointerMark.outline()), with: .color(.white))
                }
                context.stroke(
                    Path(PointerMark.rays()), with: .color(Color(red: 1, green: 0.87, blue: 0.49)),
                    style: StrokeStyle(lineWidth: 1.45, lineCap: .round))
            }
        }
        .frame(width: 100, height: 100)
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(
                .white.opacity(0.28), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.28), radius: 3, y: 3)
        .frame(width: 124, height: 124)
    }
}
try MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let output = URL(fileURLWithPath: CommandLine.arguments[1])
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let render = ImageRenderer(content: AppIcon().environment(\.colorScheme, .dark))
            render.scale = CGFloat(points * scale) / 124
            let png = NSBitmapImageRep(cgImage: render.cgImage!).representation(using: .png, properties: [:])!
            let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
            try png.write(to: output.appendingPathComponent(name))
        }
    }
}
