import Cocoa
import SwiftUI

let designs: [Font.Design] = [.rounded, .serif, .monospaced, .default]

// The most colourful hue in the cover. Grey covers give white words.
func vivid(_ image: NSImage) -> Color {
    guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
          let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return .white }
    context.draw(picture, in: CGRect(x: 0, y: 0, width: 32, height: 32))
    guard let data = context.data else { return .white }
    let pixel = data.bindMemory(to: UInt8.self, capacity: 4096)
    var score = [Double](repeating: 0, count: 12), hues = score
    for i in stride(from: 0, to: 4096, by: 4) {
        let colour = NSColor(deviceRed: Double(pixel[i]) / 255, green: Double(pixel[i + 1]) / 255, blue: Double(pixel[i + 2]) / 255, alpha: 1)
        let hue = Double(colour.hueComponent)
        let weight = Double(colour.saturationComponent * colour.saturationComponent * colour.brightnessComponent)
        let bin = Int(hue * 12) % 12
        score[bin] += weight
        hues[bin] += hue * weight
    }
    let best = score.indices.max { score[$0] < score[$1] } ?? 0
    return score[best] < 8 ? .white : Color(hue: hues[best] / score[best], saturation: 0.6, brightness: 1)
}

extension Model {
    func command(_ verb: String) {
        for id in ["com.spotify.client", "com.apple.Music"] where !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
            NSAppleScript(source: "tell application id \"\(id)\" to \(verb)")?.executeAndReturnError(nil)
            break
        }
        poll()
    }
}

// Cover in the middle, with the words shooting out from underneath it.
struct Stage: View {
    @ObservedObject var model: Model
    var preview = false
    var overlay = false
    var showClock = false
    var still = false
    @AppStorage("autoFit") var autoFit = true
    @AppStorage("area") var area = 0.9
    @AppStorage("showArt") var showArt = true
    @AppStorage("songName") var songName = true
    @AppStorage("artSize") var artSize = 0.3
    @AppStorage("fromArt") var fromArt = true
    @AppStorage("lighting") var lighting = 1
    @AppStorage("clock") var clock = true
    @AppStorage("clockDate") var clockDate = true
    @AppStorage("clockSize") var clockSize = 76.0
    @AppStorage("clockSpot") var clockSpot = 1

    var body: some View {
        GeometryReader { g in
            let w = Double(g.size.width), h = Double(g.size.height), zoom = h / 900
            let band = showClock && clock ? zoom * (70 + clockSize * (clockDate ? 1.7 : 1.3)) : 0
            let top = overlay && model.locked ? h * 0.2 : (clockSpot < 3 ? band : 0)
            let bottom = clockSpot < 3 ? 0 : band
            ZStack {
                TimelineView(.animation(minimumInterval: overlay || still ? 1 / 30 : 1 / 60,
                                        paused: still || (!preview && (!model.playing || (overlay && !model.overlayOn))))) { t in
                    scene(w, h, top, bottom, preview ? t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 9) : model.time)
                }
                if showClock { ClockView(tone: model.tone, zoom: zoom) }
            }
        }.scaleEffect(autoFit ? 1 : area)
    }

    func scene(_ w: Double, _ h: Double, _ top: Double, _ bottom: Double, _ time: Double) -> some View {
        let lines = preview ? demo : (model.playing ? model.lines : [])
        let hasArt = showArt && (preview || model.playing)
        let free = h - top - bottom
        let side = hasArt ? min(h * artSize, free * 0.42) * (model.style == 4 ? 0.55 : 1) : 0
        let artY = top + free * 0.05 + side / 2
        let wordsTop = hasArt ? artY + side / 2 + h * 0.08 : top + free * 0.1
        let room = h - bottom - wordsTop - h * 0.03
        let line = lines.last { $0.start <= time && !$0.words.isEmpty }
        let count = line?.words.joined(separator: " ").count ?? 0
        let tall = [2: 3.6, 3: 5, 4: 3.8][model.style]
        let rows = tall ?? Double(count / 18 + 1)
        let size = min(model.size * 1.2 * h / 900, room / (max(rows, 1.5) * 1.45), w / 17)
        let start = line.flatMap { spans($0).last { $0.0 <= time }?.0 } ?? -10
        let beat = exp(-max(time - start, 0) * 5)
        let along = line.map { min(max((time - $0.start) / max(min($0.end - $0.start, 5), 0.1), 0), 1) } ?? 0
        let middle = wordsTop + room / 2
        return ZStack {
            if lighting == 1 && line != nil {
                Circle().fill(RadialGradient(colors: [model.tone.opacity(0.2 + 0.3 * beat), .clear], center: .center, startRadius: 0, endRadius: h * 0.3))
                    .frame(width: h * 0.6, height: h * 0.6)
                    .position(x: w * (0.25 + 0.5 * along), y: middle)
            } else if lighting == 2 {
                model.tone.opacity(0.18 * beat)
            } else if lighting == 3 {
                model.tone.opacity(0.08 + 0.07 * sin(Date().timeIntervalSinceReferenceDate))
            }
            LyricsView(lines: lines, time: time, style: model.style, size: size, tone: fromArt ? model.tone : nil,
                       launch: hasArt ? middle - artY : 0, spot: middle / h, room: room, artist: preview ? "" : model.artist)
            if hasArt {
                ZStack {
                    Color(white: 0.15)
                    Text("♪").font(.system(size: side * 0.3)).foregroundColor(.white.opacity(0.5))
                    if let cover = model.cover { Image(nsImage: cover).resizable().scaledToFill() }
                }
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.08, style: .continuous))
                .shadow(color: model.tone.opacity(0.5), radius: side * 0.14)
                .scaleEffect(1 + 0.015 * beat)
                .position(x: w / 2, y: artY)
                if songName && model.playing {
                    Text("\(model.title) · \(model.artist)").font(.system(size: max(h * 0.018, 10), weight: .semibold))
                        .foregroundColor(.white.opacity(0.75)).lineLimit(1).frame(width: w * 0.8)
                        .position(x: w / 2, y: artY + side / 2 + h * 0.035)
                }
            }
        }
    }
}

struct ClockView: View {
    let tone: Color
    var zoom = 1.0
    @AppStorage("clock") var on = true
    @AppStorage("clock24") var full = false
    @AppStorage("clockSeconds") var seconds = false
    @AppStorage("clockDate") var date = true
    @AppStorage("clockTint") var tinted = false
    @AppStorage("clockSize") var size = 76.0
    @AppStorage("clockSpot") var spot = 1
    @AppStorage("clockWeight") var weight = 0
    @AppStorage("font") var font = 0

    func text(_ moment: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f.string(from: moment)
    }

    var body: some View {
        let places: [Alignment] = [.topLeading, .top, .topTrailing, .bottomLeading, .bottomTrailing]
        let weights: [Font.Weight] = [.thin, .regular, .bold]
        if on {
            TimelineView(.periodic(from: .now, by: 1)) { t in
                VStack(spacing: 4) {
                    Text(text(t.date, (full ? "HH:mm" : "h:mm") + (seconds ? ":ss" : "") + (full ? "" : " a")))
                        .font(.system(size: size * zoom, weight: weights[weight]))
                        .monospacedDigit()
                    if date {
                        Text(text(t.date, "EEEE, d MMMM")).font(.system(size: size * zoom * 0.24)).opacity(0.7)
                    }
                }
                .foregroundColor(tinted ? tone : .white)
                .padding(48 * zoom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: places[spot])
            }
        }
    }
}

struct SaverView: View {
    @ObservedObject var model: Model
    var body: some View {
        ZStack(alignment: .bottom) {
            Backdrop(art: model.haze)
            Stage(model: model, showClock: true)
            Text("press esc to exit").font(.footnote).foregroundColor(.white.opacity(0.3)).padding(12)
        }.ignoresSafeArea()
    }
}

struct OverlayView: View {
    @ObservedObject var model: Model
    @AppStorage("centreDesktop") var centreDesktop = false
    var body: some View {
        if model.locked || centreDesktop {
            Stage(model: model, overlay: true)
        } else {
            ZStack(alignment: .bottomLeading) {
                LiveLyrics(model: model, overlay: true)
                TrackCard(model: model).padding(.leading, 40).padding(.bottom, 110)
            }
        }
    }
}
