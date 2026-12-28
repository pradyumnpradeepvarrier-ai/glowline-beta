import Cocoa
import SwiftUI

extension Color {
    init(hex: String) {
        let v = UInt64(hex.filter(\.isHexDigit), radix: 16) ?? 0
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    var hexText: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}

var wallpaperCache: (URL, [Color])?

// Three colours sampled corner to corner from the current desktop picture.
func wallpaperColours() -> [Color] {
    guard let screen = NSScreen.screens.first, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return [.gray, .black] }
    if let saved = wallpaperCache, saved.0 == url { return saved.1 }
    var colours: [Color] = [.gray, .black]
    if let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
       let context = CGContext(data: nil, width: 3, height: 3, bitsPerComponent: 8, bytesPerRow: 12,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 3, height: 3))
        if let p = context.data?.bindMemory(to: UInt8.self, capacity: 36) {
            colours = [0, 4, 8].map { i in
                Color(.sRGB, red: Double(p[i * 4]) / 255, green: Double(p[i * 4 + 1]) / 255, blue: Double(p[i * 4 + 2]) / 255)
            }
        }
    }
    wallpaperCache = (url, colours)
    return colours
}

struct GradientSky: View {
    @AppStorage("c1") var c1 = "#FF5FA2"
    @AppStorage("c2") var c2 = "#6C4BFF"
    @AppStorage("c3") var c3 = "#00C2FF"
    @AppStorage("wallTint") var fromWallpaper = false

    var body: some View {
        let colours = fromWallpaper ? wallpaperColours() : [Color(hex: c1), Color(hex: c2), Color(hex: c3)]
        TimelineView(.animation(minimumInterval: 1 / 10)) { t in
            let a = t.date.timeIntervalSinceReferenceDate * 0.15
            LinearGradient(colors: colours, startPoint: UnitPoint(x: 0.5 + 0.5 * cos(a), y: 0.5 + 0.5 * sin(a)),
                           endPoint: UnitPoint(x: 0.5 - 0.5 * cos(a), y: 0.5 - 0.5 * sin(a)))
        }.overlay(Color.black.opacity(0.2))
    }
}

struct WallView: View {
    @ObservedObject var model: Model
    var body: some View {
        ZStack {
            Backdrop(art: model.haze)
            Stage(model: model, showClock: true, still: model.covered)
        }.ignoresSafeArea()
    }
}
