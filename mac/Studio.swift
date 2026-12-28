import SwiftUI
import ServiceManagement

let modes = [("Karaoke", "music.mic"), ("Big Word", "bolt.fill"), ("Scroll", "text.alignleft"), ("Chat", "bubble.left.and.bubble.right.fill"),
             ("Poster", "textformat.size.larger"), ("Typewriter", "keyboard"), ("Wave", "water.waves"), ("Cards", "rectangle.on.rectangle.angled")]
let scenes = ["Aurora", "Stars", "Rings", "Black", "Cover", "Gradient"]
let fontNames = ["Clean", "Futura", "Avenir", "Didot", "Serif", "Condensed", "Mono", "Script"]

struct Studio: View {
    @ObservedObject var model: Model
    let startSaver: () -> Void
    @AppStorage("backdrop") var backdrop = 4
    @AppStorage("lighting") var lighting = 1
    @AppStorage("font") var font = 0
    @AppStorage("hue") var hue = 0.11
    @AppStorage("fromArt") var fromArt = true
    @AppStorage("showArt") var showArt = true
    @AppStorage("songName") var songName = true
    @AppStorage("artSize") var artSize = 0.3
    @AppStorage("glow") var glow = 8.0
    @AppStorage("lead") var lead = 0.1
    @AppStorage("c1") var c1 = "#FF5FA2"
    @AppStorage("c2") var c2 = "#6C4BFF"
    @AppStorage("c3") var c3 = "#00C2FF"
    @AppStorage("wallTint") var wallTint = false
    @AppStorage("clock") var clock = true
    @AppStorage("clock24") var clock24 = false
    @AppStorage("clockSeconds") var clockSeconds = false
    @AppStorage("clockDate") var clockDate = true
    @AppStorage("clockTint") var clockTint = false
    @AppStorage("clockSize") var clockSize = 76.0
    @AppStorage("clockSpot") var clockSpot = 1
    @AppStorage("clockWeight") var clockWeight = 0
    @AppStorage("wallpaper") var wallpaper = false
    @AppStorage("onLock") var onLock = true
    @AppStorage("onDesktop") var onDesktop = false
    @AppStorage("centreDesktop") var centreDesktop = false
    @AppStorage("barLyrics") var barLyrics = false
    @AppStorage("idle") var idle = 2
    @AppStorage("musicOnly") var musicOnly = true
    @AppStorage("wakeOnMove") var wakeOnMove = true
    @AppStorage("corner") var corner = false
    @AppStorage("awake") var awake = false
    @AppStorage("showWindow") var showWindow = true
    @AppStorage("exitKey") var exitKey = 53
    @AppStorage("exitName") var exitName = "esc"
    @AppStorage("autoFit") var autoFit = true
    @AppStorage("area") var area = 0.9
    @State var settingsOpen = false
    @State var monitor: Any?

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("glowline beta").font(.system(size: 28, weight: .bold, design: .serif)).italic()
                Text("This app is a beta and is still being tested.").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button { settingsOpen = true } label: { Label("Settings", systemImage: "gearshape") }
            }
            ZStack {
                Backdrop(art: model.haze)
                Stage(model: model, preview: !model.playing, showClock: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.14)))
            .shadow(color: model.tone.opacity(0.35), radius: 30, y: 12)
            .allowsHitTesting(false)
            HStack(spacing: 8) {
                ForEach(modes.indices, id: \.self) { modeButton($0) }
            }
            HStack(spacing: 14) {
                Picker("", selection: $backdrop) { ForEach(scenes.indices, id: \.self) { Text(scenes[$0]).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                Picker("Font", selection: $font) { ForEach(fontNames.indices, id: \.self) { Text(fontNames[$0]).tag($0) } }.frame(width: 170)
                Slider(value: $model.size, in: 28...96) { Text("Size") }.frame(width: 170)
            }
            player
        }
        .padding(22).padding(.top, 8)
        .background {
            Backdrop(art: model.haze).overlay(Color.black.opacity(0.4)).ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $settingsOpen) {
            VStack(spacing: 0) {
                Form { settings }.formStyle(.grouped)
                Button("Done") { settingsOpen = false }.keyboardShortcut(.defaultAction).padding(12)
            }.frame(width: 470, height: 580)
        }
    }

    func modeButton(_ n: Int) -> some View {
        let on = model.style == n
        return Button { model.style = n } label: {
            VStack(spacing: 7) {
                Image(systemName: modes[n].1).font(.system(size: 19))
                Text(modes[n].0).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .foregroundColor(on ? Color.black : Color.white)
            .background(on ? Color.white : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    var player: some View {
        HStack(spacing: 14) {
            ZStack {
                Color.white.opacity(0.1)
                if let cover = model.cover { Image(nsImage: cover).resizable() }
            }.frame(width: 46, height: 46).clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(model.playing ? model.title : "Play a song to begin").font(.headline)
                Text(model.status).font(.caption).foregroundColor(.secondary)
            }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            ForEach([("backward.fill", "previous track"), ("playpause.fill", "playpause"), ("forward.fill", "next track")], id: \.1) { item in
                Button { model.command(item.1) } label: { Image(systemName: item.0).font(.title2) }.buttonStyle(.plain)
            }
            Toggle("Wallpaper", isOn: $wallpaper).toggleStyle(.button)
            Button("Screensaver", action: startSaver).buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: .command)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
    }

    @ViewBuilder var settings: some View {
        Section("Screen size") {
            Toggle("Detect and fit my screen automatically", isOn: $autoFit)
            if let s = NSScreen.main?.frame.size { Text("Detected: \(Int(s.width)) × \(Int(s.height))") }
            if !autoFit { Slider(value: $area, in: 0.6...1) { Text("Screen area used") } }
        }
        Section("Lyrics") {
            Picker("Lighting", selection: $lighting) {
                Text("Off").tag(0); Text("Follows lyrics").tag(1); Text("Word pulse").tag(2); Text("Breathe").tag(3)
            }
            Stepper(String(format: "Sync %+.1f s", lead), value: $lead, in: -3...3, step: 0.1)
            Toggle("Colour from the cover", isOn: $fromArt)
            if !fromArt { Slider(value: $hue) { Text("Colour") } }
            Slider(value: $glow, in: 0...20) { Text("Glow") }
        }
        Section("Cover art") {
            Toggle("Show cover", isOn: $showArt)
            Toggle("Song name", isOn: $songName)
            Slider(value: $artSize, in: 0.2...0.36) { Text("Size") }
        }
        Section("Gradient background") {
            Toggle("Use my wallpaper’s colours", isOn: $wallTint)
            if !wallTint { swatch("Colour 1", $c1); swatch("Colour 2", $c2); swatch("Colour 3", $c3) }
        }
        Section("Clock") {
            Toggle("Show clock", isOn: $clock)
            Toggle("24-hour", isOn: $clock24)
            Toggle("Seconds", isOn: $clockSeconds)
            Toggle("Date", isOn: $clockDate)
            Toggle("Cover colour", isOn: $clockTint)
            Slider(value: $clockSize, in: 36...120) { Text("Size") }
            Picker("Position", selection: $clockSpot) {
                Text("Top left").tag(0); Text("Top").tag(1); Text("Top right").tag(2); Text("Bottom left").tag(3); Text("Bottom right").tag(4)
            }
            Picker("Weight", selection: $clockWeight) { Text("Thin").tag(0); Text("Regular").tag(1); Text("Bold").tag(2) }
        }
        Section("Screensaver") {
            Picker("Start when idle", selection: $idle) {
                Text("Never").tag(0)
                ForEach([1, 2, 5, 10], id: \.self) { Text("\($0) min").tag($0) }
            }
            Toggle("Only while music plays", isOn: $musicOnly)
            Toggle("Top-right corner starts it", isOn: $corner)
            Toggle("Mouse movement exits", isOn: $wakeOnMove)
            Button(monitor == nil ? "Exit key: \(exitName) (change)" : "Press any key…", action: record)
        }
        Section("On your Mac") {
            Toggle("Lyrics on lock screen", isOn: $onLock)
            Toggle("Float over desktop (uses more power)", isOn: $onDesktop)
            Toggle("Big cover when floating", isOn: $centreDesktop)
            Toggle("Line in menu bar", isOn: $barLyrics)
            Toggle("Keep screen awake with music", isOn: $awake)
            Toggle("Open at login", isOn: Binding(get: { SMAppService.mainApp.status == .enabled }, set: { on in
                if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                model.objectWillChange.send()
            }))
            Toggle("Show window at launch", isOn: $showWindow)
            Button("Reset all settings", action: reset)
        }
    }

    func swatch(_ name: String, _ hex: Binding<String>) -> some View {
        HStack {
            ColorPicker(name, selection: Binding(get: { Color(hex: hex.wrappedValue) }, set: { hex.wrappedValue = $0.hexText }), supportsOpacity: false)
            TextField("", text: hex).textFieldStyle(.roundedBorder).frame(width: 100)
        }
    }

    func record() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            exitKey = Int(event.keyCode)
            exitName = event.keyCode == 53 ? "esc" : event.keyCode == 49 ? "space" : (event.charactersIgnoringModifiers?.uppercased() ?? "?")
            if let m = monitor { NSEvent.removeMonitor(m) }
            monitor = nil
            return nil
        }
    }

    func reset() {
        let id = Bundle.main.bundleIdentifier ?? ""
        UserDefaults.standard.persistentDomain(forName: id)?.keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        model.style = 0
        model.size = 52
    }
}
