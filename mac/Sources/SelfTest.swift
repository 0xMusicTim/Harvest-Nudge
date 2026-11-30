#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// `--selftest <folder>` (with `--data <empty folder> --test --no-sound`): opens every window and check-in in
/// every theme and language on made-up data, saves a picture of each into <folder>, then quits.
/// GitHub runs this after each build, so a crash or a broken layout shows up before anyone installs it.
enum SelfTest {
    private static var out: URL!
    private static var shots = 0, painted = 0
    private static var steps: [(String, () -> Void)] = []
    private static weak var app: App?

    static func start(_ app: App, out dir: URL) {
        self.app = app
        out = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // never hang a build machine
        DispatchQueue.global().asyncAfter(deadline: .now() + 240) {
            print("SELFTEST TIMEOUT")
            exit(3)
        }
        plan(app)
        next()
    }

    private static func next() {
        if steps.isEmpty {
            print("SELFTEST OK — \(shots) pictures, \(painted) views painted")
            exit(0)
        }
        let (name, fn) = steps.removeFirst()
        print("selftest: " + name)
        fn()
        // give AppKit a moment to lay out and draw before the picture
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            snap(name)
            next()
        }
    }

    private static func step(_ name: String, _ fn: @escaping () -> Void) { steps.append((name, fn)) }

    /// A picture of every visible window, drawn offscreen (no screen-recording permission needed).
    private static func snap(_ name: String) {
        let shown = NSApp.windows.filter { $0.isVisible && ours($0) }
        print("    showing: " + shown.map { $0.title.isEmpty ? String(describing: type(of: $0)) : $0.title }.joined(separator: " · "))
        for w in NSApp.windows where w.isVisible && ours(w) {
            guard let v = w.contentView, v.bounds.width > 0, v.bounds.height > 0 else { continue }
            #if !canImport(AppKit)
            drawTree(v)      // Linux smoke test: no pixels, but every paint routine runs
            #endif
            guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
            v.cacheDisplay(in: v.bounds, to: rep)
            guard let png = rep.representation(using: .png, properties: [:]) else { continue }
            shots += 1
            let title = w.title.isEmpty ? String(describing: type(of: w)) : w.title
            let safe = String(title.map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(40))
            let file = out.appendingPathComponent(String(format: "%03d", shots) + "-" + name + "-" + safe + ".png")
            try? png.write(to: file)
        }
    }

    #if !canImport(AppKit)
    private static func drawTree(_ v: NSView) {
        if v.isHidden { return }
        v.draw(v.bounds)
        painted += 1
        for c in v.subviews { drawTree(c) }
    }
    #endif

    /// Our windows and panels (not the menu-bar item's own window).
    private static func ours(_ w: NSWindow) -> Bool { return w is ThemedWindow || w is NSPanel }

    private static func closeAll(_ app: App) {
        if let p = app.popup { app.popup = nil; p.close() }
        Toast.hide()
        for w in NSApp.windows where w.isVisible && ours(w) { w.close() }
    }

    /// Three weeks of believable entries: projects, lunch, a coffee break, an idle stretch.
    private static func seed(_ app: App) {
        let st = app.store
        let now = Date()
        let today = T.workDay(now)
        let projects = ["Adaptive Video", "Pitch deck — Q1", "Admin", "Website refresh"]
        for back in stride(from: 20, through: 0, by: -1) {
            let day = T.addDays(today, -back)
            if T.weekdayIndex(day) >= 5 { continue }
            let key = T.dayKey(day)
            var m = 9 * 60 + (back % 3) * 10
            func add(_ p: String, _ len: Int, note: String? = nil, idle: Bool = false) {
                let s = T.at(day, m), e = T.at(day, m + len)
                st.data.entries.append(Entry(date: key, project: p, minutes: len, start: T.clock(s), end: T.clock(e),
                                             created: T.iso(e), note: note, idle: idle))
                if !idle { _ = st.touch(p, e) }     // idle time isn't a project
                m += len
            }
            add(projects[back % 4], 95, note: back % 2 == 0 ? "storyboard v2" : nil)
            add("Coffee", 15)
            add(projects[(back + 1) % 4], 80)
            add("Lunch", 40 + (back % 4) * 5)
            add(projects[(back + 2) % 4], 120, note: "client call")
            if back % 5 == 0 { add("Idle", 25, idle: true) }
            if back > 0 { add(projects[back % 4], 70) }
        }
        st.data.state.clockedIn = true
        st.data.state.clockInAt = T.iso(T.at(today, 9 * 60))
        st.data.state.lastMarkAt = T.iso(T.addMinutes(now, -75))
        st.data.state.nextPromptAt = T.iso(T.addMinutes(now, 60))
        st.data.state.current = "Adaptive Video"
        st.data.state.currentSince = T.iso(T.addMinutes(now, -75))
        app.afterChange()
    }

    private static func plan(_ app: App) {
        step("welcome") {}      // a fresh data folder: the app opened its welcome window by itself
        step("welcome-done") { for w in NSApp.windows where w is WelcomeWindow { w.close() } }   // → clock-in prompt + toast
        step("seed") { closeAll(app); seed(app) }
        step("checkin") { app.showCheckIn(auto: false) }
        step("clockout") { app.requestClockOut() }
        step("switch") { app.showSwitch() }
        step("manual") { app.showManual(T.workDay(Date())) }
        step("edit") {
            if let e = app.store.data.entries.last(where: { !$0.idle }) { app.showEdit(e) }
        }
        step("windows") {
            closeAll(app)
            app.showMain()
            app.showReport(T.weekStart(T.addDays(T.workDay(Date()), -7)))
            app.showStats()
            app.showSettings()
        }
        let ranges: [(String, StatRange)] = [("week", .week), ("month", .month), ("all", .all)]
        for (rn, r) in ranges {
            for (pn, f) in [("top", CGFloat(0)), ("middle", CGFloat(0.5)), ("bottom", CGFloat(1))] {
                step("stats-\(rn)-\(pn)") {
                    for w in NSApp.windows { if let s = w as? StatsWindow { s.showRange(r); s.scrollTo(f) } }
                }
            }
        }
        for theme in Theme.names {
            step("theme-" + theme) { app.setTheme(theme) }
        }
        step("theme-reset") { app.setTheme("dark") }
        for code in L.codes {
            step("lang-" + code) {
                closeAll(app)
                app.setLanguage(code)
                app.showMain()
                app.showStats()
                app.showSettings()
                app.showCheckIn(auto: false)
            }
        }
        step("lang-reset") { closeAll(app); app.setLanguage("en") }
    }
}
