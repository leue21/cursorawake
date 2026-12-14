import AppKit
import SwiftUI

struct AppIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.indigo, Color(red: 0.08, green: 0.09, blue: 0.25)], startPoint: .top,
                endPoint: .bottom)
            Horizon(light: Daylight(phase: 0.07))
                .frame(width: 210, height: 115)
                .offset(x: -19, y: 4)
            Image(systemName: "cursorarrow")
                .font(.system(size: 57, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 3, y: 2).offset(x: -11, y: 3)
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
