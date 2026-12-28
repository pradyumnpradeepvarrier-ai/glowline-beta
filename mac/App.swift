import Cocoa
import SwiftUI

let demo = parse("[00:00.00] your words will glow right here\n[00:03.00] every beat lights the next one\n[00:06.00] pick a style that feels like you")

struct Flip: ViewModifier {
    let angle: Double
    func body(content: Content) -> some View {
        content.rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0)).opacity(angle == 0 ? 1 : 0)
    }
}

struct Backdrop: View {
    @AppStorage("backdrop") var kind = 4
    let art: NSImage?
    @AppStorage("hue2") var hue = 0.88

    var body: some View {
        if kind == 5 {
            GradientSky()
        } else if kind == 4, let art = art {
            ArtBackdrop(art: art)
        } else {
        TimelineView(.animation(minimumInterval: 1 / 20)) { timeline in
            Canvas { g, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let w = Double(size.width), h = Double(size.height)
                func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
                    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
                func tint(_ shift: Double) -> Color {
                    Color(hue: (hue + shift).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 0.65)
                }
                if kind == 0 || kind == 4 { // Aurora
                    for i in 0..<5 {
                        let d = Double(i)
                        let x = w * (0.5 + 0.42 * sin(t * 0.11 * (d + 1) + d))
                        let y = h * (0.5 + 0.4 * cos(t * 0.07 * (d + 2) + d * 2))
                        let r = w * 0.32
                        g.fill(circle(x, y, r), with: .radialGradient(Gradient(colors: [tint(d * 0.06).opacity(0.8), .clear]),
                            center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
                    }
                } else if kind == 1 { // Stars
                    for i in 0..<220 {
                        let d = Double(i)
                        let depth = (d * 0.618).truncatingRemainder(dividingBy: 1)
                        let x = ((d * 0.7548).truncatingRemainder(dividingBy: 1) * w + t * (6 + depth * 40))
                            .truncatingRemainder(dividingBy: w)
                        let y = (d * 0.5698).truncatingRemainder(dividingBy: 1) * h
                        g.fill(circle(x, y, 0.5 + depth * 1.8), with: .color(.white.opacity(0.25 + depth * 0.6)))
                    }
                } else if kind == 2 { // Rings
                    for i in 0..<8 {
                        let p = (t * 0.1 + Double(i) / 8).truncatingRemainder(dividingBy: 1)
                        g.stroke(circle(w / 2, h / 2, p * w * 0.65),
                                 with: .color(tint(0).opacity(1 - p)), lineWidth: 3)
                    }
                }
            }
        }.background(Color.black)
        .overlay(RadialGradient(colors: [.clear, .black.opacity(0.6)], center: .center, startRadius: 200, endRadius: 1100))
        }
    }
}

struct LiveLyrics: View {
    @ObservedObject var model: Model
    var scale = 1.0
    var overlay = false
    @AppStorage("fromArt") var fromArt = true
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !model.playing || (overlay && !model.overlayOn))) { _ in
            LyricsView(lines: model.playing ? model.lines : [], time: model.time, style: model.style, size: model.size * scale, tone: fromArt ? model.tone : nil, artist: model.artist)
        }
    }
}

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) {}
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Model()
    var overlay: NSWindow!
    var studio: NSWindow?
    var saver: NSWindow?
    var wall: NSWindow?
    var exitMonitor: Any?
    var item: NSStatusItem!
    var locked = false
    var saverSince = Date()
    var awake: NSObjectProtocol?
    let noNap = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Lyrics timing")
    var prefs: UserDefaults { .standard }

    func window<V: View>(_ rect: NSRect, _ mask: NSWindow.StyleMask, _ view: V) -> NSWindow {
        let w = KeyWindow(contentRect: rect, styleMask: mask, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: view)
        w.setContentSize(rect.size)
        return w
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        prefs.register(defaults: ["idle": 2, "musicOnly": true, "onLock": true, "onDesktop": false, "lead": 0.1, "showWindow": true, "wakeOnMove": true, "exitKey": 53])
        if prefs.integer(forKey: "version") < 3 { // start this version in album art mode
            for key in ["onDesktop", "wallpaper", "glow", "style"] { prefs.removeObject(forKey: key) }
            prefs.set(3, forKey: "version")
        }

        let frame = NSScreen.screens[0].frame
        overlay = window(frame, .borderless, OverlayView(model: model))
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        overlay.ignoresMouseEvents = true
        overlay.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        overlay.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        overlay.canBecomeVisibleWithoutLogin = true
        overlay.setFrame(frame, display: true)
        overlay.alphaValue = 0
        overlay.orderFrontRegardless()
        pinAboveLockScreen(overlay)

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            guard let f = NSScreen.screens.first?.frame else { return }
            self.overlay.setFrame(f, display: true)
            self.wall?.setFrame(f, display: true)
        }
        let center = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked",
                     "com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            center.addObserver(self, selector: #selector(heard(_:)), name: Notification.Name(name), object: nil,
                               suspensionBehavior: .deliverImmediately)
        }

        let bar = NSMenu(), appItem = NSMenuItem(), appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Glowline", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        bar.addItem(appItem)
        let editItem = NSMenuItem(), edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        bar.addItem(editItem)
        NSApp.mainMenu = bar

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "♪"
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Glowline", action: #selector(showStudio), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Start screensaver", action: #selector(startSaver), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu

        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.model.poll() }
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in self.checkIdle(); self.refresh() }
        if prefs.bool(forKey: "showWindow") { showStudio() }
    }

    // Lock, play, pause and skip arrive here as soon as they happen.
    @objc func heard(_ note: Notification) {
        let name = note.name.rawValue
        if name.hasPrefix("com.apple.screenIs") {
            locked = name == "com.apple.screenIsLocked"
            model.locked = locked
            if locked { stopSaver() }
        } else if note.userInfo?["Player State"] as? String != "Stopped" {
            model.poll()
        }
        refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showStudio()
        return true
    }

    // Frees the settings window (and its animation) once it is closed.
    func windowWillClose(_ note: Notification) { DispatchQueue.main.async { self.studio = nil } }

    @objc func showStudio() {
        if studio == nil {
            studio = window(NSRect(x: 0, y: 0, width: min(1000, NSScreen.main?.visibleFrame.width ?? 1000), height: min(780, (NSScreen.main?.visibleFrame.height ?? 810) - 30)), [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                            Studio(model: model, startSaver: { [unowned self] in self.startSaver() }))
            studio?.title = "Glowline beta"
            studio?.titlebarAppearsTransparent = true
            studio?.titleVisibility = .hidden
            studio?.appearance = NSAppearance(named: .darkAqua)
            studio?.center()
            studio?.delegate = self
        }
        studio?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func startSaver() {
        guard saver == nil, let screen = NSScreen.main else { return }
        let w = window(screen.frame, .borderless, SaverView(model: model))
        w.level = .screenSaver
        w.setFrame(screen.frame, display: true)
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        NSCursor.hide()
        saver = w
        saverSince = Date()
        w.acceptsMouseMovedEvents = true
        exitMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .mouseMoved, .scrollWheel]) { event in
            if event.type == .keyDown {
                let key = Int(event.keyCode)
                if key == 123 || key == 124 { // arrows nudge the sync
                    self.prefs.set(self.prefs.double(forKey: "lead") + (key == 124 ? 0.1 : -0.1), forKey: "lead")
                }
                if key == 53 || key == self.prefs.integer(forKey: "exitKey") {
                    self.stopSaver()
                    self.showStudio()
                }
            } else if Date().timeIntervalSince(self.saverSince) > 1 && (event.type != .mouseMoved || self.prefs.bool(forKey: "wakeOnMove")) {
                self.stopSaver()
            }
            return nil
        }
    }

    func stopSaver() {
        guard saver != nil else { return }
        saver?.orderOut(nil)
        saver = nil
        NSCursor.unhide()
        if let m = exitMonitor { NSEvent.removeMonitor(m) }
        exitMonitor = nil
    }

    func since(_ type: CGEventType) -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
    }

    func checkIdle() {
        let idle = since(CGEventType(rawValue: ~0)!)
        if saver != nil {
            // Backup for when macOS has not given the app focus.
            if !NSApp.isActive && idle < 0.5 && Date().timeIntervalSince(saverSince) > 1.5 { stopSaver() }
        } else if !locked {
            let limit = prefs.double(forKey: "idle") * 60
            let mouse = NSEvent.mouseLocation, screen = NSScreen.screens[0].frame
            let cornered = prefs.bool(forKey: "corner") && mouse.x > screen.maxX - 4 && mouse.y > screen.maxY - 4
            if cornered || (limit > 0 && idle > limit && (model.playing || !prefs.bool(forKey: "musicOnly"))) { startSaver() }
        }
    }

    // A window just above the desktop picture and below the icons.
    func syncWallpaper() {
        if !prefs.bool(forKey: "wallpaper") {
            wall?.orderOut(nil)
            wall = nil
        } else if wall == nil {
            let frame = NSScreen.screens[0].frame
            let w = window(frame, .borderless, WallView(model: model))
            w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            w.ignoresMouseEvents = true
            w.setFrame(frame, display: true)
            w.orderFront(nil)
            wall = w
        }
    }

    func refresh() {
        let allowed = locked ? prefs.bool(forKey: "onLock") : prefs.bool(forKey: "onDesktop") && !prefs.bool(forKey: "wallpaper") && studio?.isKeyWindow != true
        let show = model.playing && saver == nil && allowed
        overlay.alphaValue = show ? 1 : 0
        if model.overlayOn != show { model.overlayOn = show }
        let words = model.lines.last { $0.start <= model.time }?.words.joined(separator: " ") ?? ""
        item.button?.title = model.playing && prefs.bool(forKey: "barLyrics") ? "♪ " + words.prefix(40) : "♪"
        syncWallpaper()
        let covered = !(wall?.occlusionState.contains(.visible) ?? true)
        if model.covered != covered { model.covered = covered }
        let want = saver != nil || (prefs.bool(forKey: "awake") && model.playing)
        if want && awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "Showing lyrics")
        } else if !want, let activity = awake {
            ProcessInfo.processInfo.endActivity(activity)
            awake = nil
        }
    }
}

@main enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
