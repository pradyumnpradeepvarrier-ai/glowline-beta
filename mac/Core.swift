import Cocoa
import SwiftUI

struct Line { let start: Double; let end: Double; let words: [String]; var times: [(Double, Double)] = [] }
struct Hit: Decodable { let duration: Double?; let syncedLyrics: String?; let lyricsfile: String? }

// Turns "[01:02.50] some words" rows into timed lines.
func parse(_ lrc: String) -> [Line] {
    let rows: [(Double, [String])] = lrc.split(separator: "\n").compactMap { row in
        guard row.hasPrefix("["), let close = row.firstIndex(of: "]") else { return nil }
        let clock = row[row.index(after: row.startIndex)..<close].split(separator: ":")
        guard clock.count == 2, let m = Double(clock[0]), let s = Double(clock[1]) else { return nil }
        return (m * 60 + s, row[row.index(after: close)...].split(separator: " ").map(String.init))
    }
    return rows.enumerated().map { i, row in
        Line(start: row.0, end: i + 1 < rows.count ? rows[i + 1].0 : row.0 + 5, words: row.1)
    }
}

// Real word timings when the database has them. Otherwise the whole line flows in
// quickly as it starts, so it can never lag or run ahead of the song.
func spans(_ line: Line) -> [(Double, Double)] {
    if !line.times.isEmpty { return line.times }
    let step = min(0.07, 0.5 / Double(max(line.words.count, 1)))
    return line.words.indices.map { (line.start + Double($0) * step, line.start + Double($0) * step + 0.18) }
}

// For the word-at-a-time modes: real timings, or else a share of the line by length.
func estimate(_ line: Line) -> [(Double, Double)] {
    if !line.times.isEmpty { return line.times }
    let weights = line.words.map { Double($0.count) + 2 }
    let total = max(weights.reduce(0, +), 1)
    let length = min((line.end - line.start) * 0.85, total * 0.09 + 0.4)
    var at = line.start
    return weights.map { weight in
        let start = at
        at += length * weight / total
        return (start, at)
    }
}

// Reads LRCLIB's lyricsfile: lines, each with optional word timings.
func parseFile(_ yaml: String) -> [Line] {
    struct Item { var text = "", start = -1.0, end = -1.0 }
    var found: [(Item, [Item])] = [], base = -1, wordDash = 0, inside = false, inWord = false
    for raw in yaml.components(separatedBy: "\n") {
        let row = raw.trimmingCharacters(in: .whitespaces)
        let indent = raw.prefix { $0 == " " }.count
        if row.isEmpty { continue }
        if indent == 0 && !row.hasPrefix("-") { inside = row.hasPrefix("lines:"); continue }
        if !inside { continue }
        var pair = Substring(row)
        if row.hasPrefix("- ") {
            pair = row.dropFirst(2)
            if base < 0 { base = indent }
            inWord = indent > base
            if !inWord { found.append((Item(), [])) } else if !found.isEmpty { wordDash = indent; found[found.count - 1].1.append(Item()) }
        }
        guard !found.isEmpty, let colon = pair.firstIndex(of: ":") else { continue }
        let key = String(pair[..<colon])
        let value = pair[pair.index(after: colon)...].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        let i = found.count - 1
        var item = found[i].0
        let forWord = inWord && !found[i].1.isEmpty && (row.hasPrefix("- ") || indent > wordDash)
        if forWord { item = found[i].1[found[i].1.count - 1] }
        if key == "text" { item.text = value }
        if key == "start_ms" { item.start = Double(value) ?? -1 }
        if key == "end_ms" { item.end = Double(value) ?? -1 }
        if forWord { found[i].1[found[i].1.count - 1] = item } else { found[i].0 = item }
    }
    return found.indices.compactMap { i in
        let (line, words) = found[i]
        guard line.start >= 0 else { return nil }
        let next = i + 1 < found.count ? found[i + 1].0.start / 1000 : line.start / 1000 + 5
        let timed = words.filter { $0.start >= 0 && !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if timed.isEmpty { return Line(start: line.start / 1000, end: next, words: line.text.split(separator: " ").map(String.init)) }
        let times = timed.indices.map { n -> (Double, Double) in
            let start = timed[n].start / 1000
            let after = n + 1 < timed.count ? timed[n + 1].start / 1000 : min(next, start + 0.8)
            return (start, timed[n].end > 0 ? timed[n].end / 1000 : after)
        }
        return Line(start: line.start / 1000, end: next, words: timed.map { $0.text.trimmingCharacters(in: .whitespaces) }, times: times)
    }
}

func osascript(_ source: String) -> (output: String, error: String) {
    let task = Process(), out = Pipe(), err = Pipe()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    task.arguments = ["-e", source]
    task.standardOutput = out
    task.standardError = err
    do { try task.run() } catch { return ("", "") }
    let output = out.fileHandleForReading.readDataToEndOfFile()
    let problem = err.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    return (String(decoding: output, as: UTF8.self), String(decoding: problem, as: UTF8.self))
}

final class Model: ObservableObject {
    @Published var lines: [Line] = []
    @Published var style = UserDefaults.standard.integer(forKey: "style") {
        didSet { UserDefaults.standard.set(style, forKey: "style") }
    }
    @Published var size = UserDefaults.standard.object(forKey: "size") as? Double ?? 52 {
        didSet { UserDefaults.standard.set(size, forKey: "size") }
    }
    var status = "Play something in Spotify or Music"
    @Published var overlayOn = false
    private var cache: [String: [Line]] = [:]
    @Published var playing = false
    var time: Double { position + Date().timeIntervalSince(polled) + UserDefaults.standard.double(forKey: "lead") }
    private var scripts: [String: NSAppleScript] = [:]
    var track = ""
    private var position = 0.0, polled = Date()
    var title = "", artist = ""
    @Published var cover: NSImage?
    @Published var haze: NSImage?
    @Published var tone = Color.white
    @Published var locked = false
    @Published var covered = false

    private let queue = DispatchQueue(label: "glowline.player", qos: .userInitiated)
    private var busy = false

    func setPlaying(_ value: Bool) { if playing != value { playing = value } }

    // The player is asked on a background thread, so the screen never stalls.
    func poll() {
        if busy { return }
        let running = [("com.spotify.client", 1000.0), ("com.apple.Music", 1.0)]
            .filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.0).isEmpty }
        if running.isEmpty { return setPlaying(false) }
        busy = true
        queue.async {
            var parts: [String] = [], unit = 1.0, denied = false
            for (id, scale) in running {
                let art = scale == 1000 ? "try\nset c to artwork url of current track\nend try" : ""
                let reply = osascript("""
                tell application id "\(id)"
                  if player state is playing then
                    set c to ""
                    \(art)
                    set n to name of current track
                    set a to artist of current track
                    set b to album of current track
                    set d to duration of current track
                    return n & linefeed & a & linefeed & d & linefeed & c & linefeed & b & linefeed & player position
                  end if
                end tell
                """)
                if reply.error.contains("-1743") { denied = true }
                let rows = reply.output.components(separatedBy: "\n")
                if rows.count >= 6 { parts = rows; unit = scale; break }
            }
            let result = (parts: parts, unit: unit, denied: denied, stamp: Date().addingTimeInterval(-0.03))
            DispatchQueue.main.async {
                self.busy = false
                if result.denied { self.status = "Allow access in System Settings > Privacy & Security > Automation" }
                self.apply(result.parts, result.unit, result.stamp)
            }
        }
    }

    private func apply(_ parts: [String], _ unit: Double, _ stamp: Date) {
        func number(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: ".")) }
        guard parts.count >= 6, let now = number(parts[5]) else { return setPlaying(false) }
        let name = parts[0], by = parts[1]
        let predicted = position + stamp.timeIntervalSince(polled)
        position = playing && abs(now - predicted) < 0.3 ? predicted + (now - predicted) * 0.3 : now
        polled = stamp
        setPlaying(true)
        if track != name + by {
            track = name + by
            title = name
            artist = by
            load(name, by, parts[4], (number(parts[2]) ?? 0) / unit)
            loadCover(parts[3], name, by)
        }
    }

    // Only the exact-match lookup carries word-by-word timing, so it is tried first.
    private func load(_ name: String, _ artist: String, _ album: String, _ duration: Double) {
        if let saved = cache[track] { lines = saved; status = "\(name): synced"; return }
        lines = []
        status = "\(name): searching for lyrics"
        let wanted = track
        let short = name.components(separatedBy: " - ")[0].components(separatedBy: " (")[0].components(separatedBy: " [")[0]
        func request(_ path: String, _ items: [String: String], _ done: @escaping (Data?) -> Void) {
            var url = URLComponents(string: "https://lrclib.net/api/" + path)!
            url.queryItems = items.map { URLQueryItem(name: $0.key, value: $0.value) }
            var ask = URLRequest(url: url.url!)
            ask.setValue("Glowline/2.0 (personal project)", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: ask) { data, _, _ in done(data) }.resume()
        }
        func read(_ hit: Hit?) -> [Line] {
            let worded = parseFile(hit?.lyricsfile ?? "")
            return worded.isEmpty ? parse(hit?.syncedLyrics ?? "") : worded
        }
        func finish(_ found: [Line]) {
            DispatchQueue.main.async {
                guard wanted == self.track else { return }
                self.status = found.isEmpty ? "\(name): no synced lyrics found"
                    : found.contains(where: { !$0.times.isEmpty }) ? "\(name): word-by-word timing" : "\(name): line timing"
                if !found.isEmpty { self.cache[wanted] = found }
                self.lines = found
            }
        }
        request("get", ["track_name": name, "artist_name": artist, "album_name": album, "duration": String(Int(duration.rounded()))]) { data in
            let exact = read(data.flatMap { try? JSONDecoder().decode(Hit.self, from: $0) })
            if !exact.isEmpty { return finish(exact) }
            request("search", ["track_name": short, "artist_name": artist]) { data in
                let hits = data.flatMap { try? JSONDecoder().decode([Hit].self, from: $0) } ?? []
                let best = hits.filter { $0.syncedLyrics != nil }
                    .min { abs(($0.duration ?? 0) - duration) < abs(($1.duration ?? 0) - duration) }
                finish(read(best))
            }
        }
    }
}

// Uses Apple's private SkyLight framework so the window can sit above the lock screen.
func pinAboveLockScreen(_ window: NSWindow) {
    guard let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
          dlsym(lib, "SLSSpaceAddWindowsAndRemoveFromSpaces") != nil else { return }
    func sym<T>(_ name: String, _ type: T.Type) -> T { unsafeBitCast(dlsym(lib, name), to: type) }
    typealias Main = @convention(c) () -> Int32
    typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    typealias Level = @convention(c) (Int32, Int32, Int32) -> Int32
    typealias Show = @convention(c) (Int32, CFArray) -> Int32
    typealias Add = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32
    let connection = sym("SLSMainConnectionID", Main.self)()
    let space = sym("SLSSpaceCreate", Create.self)(connection, 1, 0)
    _ = sym("SLSSpaceSetAbsoluteLevel", Level.self)(connection, space, 400)
    _ = sym("SLSShowSpaces", Show.self)(connection, [space] as CFArray)
    _ = sym("SLSSpaceAddWindowsAndRemoveFromSpaces", Add.self)(connection, space, [window.windowNumber] as CFArray, 7)
}

