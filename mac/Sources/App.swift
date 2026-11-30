#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// Menu-bar app: owns the data, the schedule, the menu-bar item and every window. (App.cs on Windows.)
final class App: NSObject, NSMenuDelegate {
    static let whatsNew = "New: Harvest Nudge for Mac — the same check-ins, Idle button, stats and languages, in your menu bar."

    let store: Store
    var cfg: AppSettings { return store.data.settings }
    var st: AppState { return store.data.state }
    var hotkeyOk = false
    var quitting = false
    var popup: Popup?
    var awayMin = 0

    private var main: MainWindow?
    private var report: ReportWindow?
    private var stats: StatsWindow?
    private var settings: SettingsWindow?
    private var welcome: WelcomeWindow?
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    let tracker: ActivityTracker
    let learner: Learner
    private var tickTimer: Timer?
    private var trackTimer: Timer?
    private var lastTick = Date(), lastSave = Date()
    private var idleStart: Date?
    private let args: [String]
    private let testMode: Bool
    private var saveErrorShown = false, shutDown = false
    private let startedAt = Date()

    init(store: Store, args: [String]) {
        self.store = store
        self.args = args
        testMode = args.contains("--test")
        tracker = ActivityTracker(dataDir: store.dir)
        learner = Learner(dataDir: store.dir)
        super.init()
        if !args.contains("--no-sound") { soundOn = true }
        tracker.setExclude(cfg.activityExclude)
        tracker.load(Date(), keepDays: cfg.activityKeepDays)
        tracker.foreground = { [weak self] in Platform.foreground(titles: self?.titlesOn ?? false) }
        learner.load()
        store.renamed = { [weak self] o, n in self?.learner.rename(o, n) }
        buildMenuBar()
        trackTimer = repeating(ActivityTracker.sampleSeconds) { [weak self] in
            guard let me = self else { return }
            me.tracker.enabled = me.cfg.trackActivity && me.st.clockedIn   // only while you're on the clock
            me.tracker.sample(Date(), idle: Platform.idleSeconds() >= Double(me.cfg.idleMin * 60))
        }
        if !testMode {
            hotkeyOk = Platform.registerHotkey { [weak self] in self?.onHotkey() }
            Platform.setOpenAtLogin(cfg.startWithWindows)
        }
        lastTick = Date(); lastSave = Date()
        tickTimer = repeating(10) { [weak self] in self?.tick() }
        let nc = NSWorkspace.shared.notificationCenter
        _ = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.safeSave() }
        DispatchQueue.main.async { [weak self] in self?.onStarted() }
    }

    private var soundOn = false
    /// Window titles need Accessibility; without it suggestions work from app names.
    var titlesOn: Bool { return Platform.accessibilityAllowed }

    /// Timers that keep running while a menu is open.
    private func repeating(_ seconds: Double, _ fn: @escaping () -> Void) -> Timer {
        let t = Timer(timeInterval: seconds, repeats: true) { _ in fn() }
        RunLoop.main.add(t, forMode: .common)
        return t
    }

    // MARK: startup

    private func onStarted() {
        let now = Date()
        let firstRun = !store.fileExists
        if let w = store.loadWarning { Toast.show("Harvest Nudge", w) }
        if args.contains("--updated") { Toast.show(L.tr("Harvest Nudge updated"), L.tr(App.whatsNew)) }

        if st.clockedIn {
            let mark = T.parse(st.lastMarkAt) ?? now
            var lastSeen = T.parse(st.lastSeenAt) ?? mark
            if lastSeen < mark { lastSeen = mark }
            let stale = T.workDay(lastSeen) != T.workDay(now)
            if stale || now.timeIntervalSince(lastSeen) >= 3 * 3600 { recover(mark, lastSeen, now) }
            else if now.timeIntervalSince(lastSeen) >= 120 { awayMin += Int((now.timeIntervalSince(lastSeen) / 60).rounded()) }
        } else if firstRun {
            showWelcome()
        } else if shouldAskClockIn {
            let nag = T.parse(st.nextNagAt)
            if nag == nil || now >= nag! { showClockIn(auto: true) }
        }
        if firstRun { safeSave() }
        updateMenuBar()
    }

    /// Clocked in, but the app/Mac was gone for a while or it's a new day.
    private func recover(_ mark: Date, _ left0: Date, _ now: Date) {
        let stale = T.workDay(left0) != T.workDay(now)
        let leftAt = left0 < mark ? mark : left0
        if stale && T.minutes(mark, leftAt) < 5 {
            clockOut(leftAt)
            safeSave()
            Toast.show(L.f("Clocked you out of {0}", L.dowLong(leftAt)), L.tr("Nothing was left unlogged."))
            if shouldAskClockIn { showClockIn(auto: true) }
            return
        }
        let p = Popup(self, .recover, auto: true)
        p.periodStart = mark; p.periodEnd = leftAt; p.staleDay = stale; p.awayLen = now.timeIntervalSince(leftAt)
        p.suggestion = buildSuggestion(mark, leftAt)
        open(p, activate: false, chime: true)
    }

    // MARK: the clock

    private func tick() {
        let now = Date()
        let gap = now.timeIntervalSince(lastTick)
        lastTick = now
        let idleSec = Platform.idleSeconds()
        let idleNow = idleSec >= Double(cfg.idleMin * 60)

        if gap >= 120 && idleStart == nil { idleStart = now.addingTimeInterval(-gap) }          // sleep
        if idleNow && idleStart == nil { idleStart = now.addingTimeInterval(-idleSec) }
        if !idleNow, let from = idleStart {
            idleStart = nil
            onReturned(from, now)
        }
        if now.timeIntervalSince(lastSave) >= 120 { safeSave() }
        if installPendingUpdate() { return }
        maybeCheckGitHub(now)

        if let p = popup {
            p.live(now, awayMin: awayMin)
            if p.auto && !p.interacted && !idleNow && now.timeIntervalSince(p.lastNudge) >= 15 * 60 {
                p.lastNudge = now
                sound(soft: true)
                p.pulseIt()
            }
        } else if !idleNow {
            if st.clockedIn {
                let next = T.parse(st.nextPromptAt)
                if next == nil || now >= next! { showCheckIn(auto: true) }
            } else if shouldAskClockIn {
                if let nag = T.parse(st.nextNagAt), now >= nag { showClockIn(auto: true) }
            }
        }
        updateMenuBar()
        if let m = main, m.isVisible { m.refreshStatus() }
    }

    private func onReturned(_ from: Date, _ now: Date) {
        let away = now.timeIntervalSince(from)
        if away < 60 || !st.clockedIn { return }
        let stale = T.workDay(from) != T.workDay(now)
        if stale || away >= 3 * 3600 {
            if let p = popup, p.mode == .checkIn || p.mode == .recover { popup = nil; p.close() }
            if popup == nil {
                recover(T.parse(st.lastMarkAt) ?? from, from, now)
                return
            }
        }
        awayMin += Int((away / 60).rounded())
    }

    // MARK: actions

    func toggleClock() { if st.clockedIn { requestClockOut() } else { showClockIn(auto: false) } }

    func showCheckIn(auto: Bool) {
        if !st.clockedIn { showManual(T.workDay(Date())); return }
        let start = T.parse(st.lastMarkAt) ?? Date()
        let p = Popup(self, .checkIn, auto: auto)
        p.periodStart = start; p.periodEnd = Date(); p.awayMin = awayMin
        p.suggestion = buildSuggestion(start, Date())
        open(p, activate: !auto, chime: auto)
    }

    func showClockIn(auto: Bool) {
        if st.clockedIn { return }
        open(Popup(self, .clockIn, auto: auto), activate: !auto, chime: auto)
    }

    func requestClockOut() {
        if !st.clockedIn { return }
        let now = Date()
        let mark = T.parse(st.lastMarkAt) ?? now
        if T.minutes(mark, now) < 5 {
            if let p = popup, p.mode == .checkIn { popup = nil; p.close() }
            clockOut(now)
            afterChange()
            return
        }
        let p = Popup(self, .clockOut, auto: false)
        p.periodStart = mark; p.periodEnd = now; p.awayMin = awayMin
        p.suggestion = buildSuggestion(mark, now)
        open(p, activate: true, chime: false)
    }

    func showSwitch() { open(Popup(self, .switchTo, auto: false), activate: true, chime: false) }

    private func showWeekDone(_ weekStart: Date) {
        let p = Popup(self, .weekDone, auto: true)
        p.weekStart = weekStart
        open(p, activate: true, chime: false)
    }

    func buildSuggestion(_ start: Date, _ end: Date) -> Suggestion? {
        let spans = cfg.trackActivity ? tracker.inRange(start, end) : []
        // What you were on when this stretch began: the current project, unless you switched to it
        // during the stretch — then it's whatever you logged last before the stretch.
        var ctx: String? = st.current != nil && store.isBreak(st.current) ? nil : st.current
        if let since = T.parse(st.currentSince), since > start {
            let startKey = T.iso(start)
            ctx = store.data.entries.filter { ($0.created ?? "") <= startKey && !$0.idle && !store.isBreak($0.project) }
                .max { a, b in ((a.created ?? ""), a.date, (a.end ?? "")) < ((b.created ?? ""), b.date, (b.end ?? "")) }?.project
        }
        return Suggestion.build(store, learner, spans, st.switches, context: ctx, start: start, end: end)
    }

    func showManual(_ day: Date) {
        let p = Popup(self, .manual, auto: false)
        p.day = day
        open(p, activate: true, chime: false)
    }

    func showEdit(_ e: Entry) {
        let p = Popup(self, .edit, auto: false)
        p.day = T.parseDay(e.date) ?? T.startOfDay(Date())
        p.editing = e
        open(p, activate: true, chime: false)
    }

    private func open(_ p: Popup, activate: Bool, chime: Bool) {
        if let old = popup { popup = nil; old.close() }
        popup = p
        p.build()
        p.show(activate: activate)
        if chime { sound(soft: false) }
        if let m = main, m.isVisible { m.refreshStatus() }
    }

    func onPopup(_ p: Popup, _ a: PopupAction, _ rows: [Row]?) {
        let now = Date()
        var next: (() -> Void)?
        var showDay: Date?
        switch a {
        case .log:
            guard let rows = rows else { return }
            if p.mode == .recover {
                store.addRows(T.workDay(p.periodEnd), rows, end: p.periodEnd, now: now)
                learn(p, rows)
                showDay = T.workDay(p.periodEnd)
                if p.staleDay {
                    clockOut(p.periodEnd)
                    if shouldAskClockIn { next = { [weak self] in guard let me = self else { return }; me.open(Popup(me, .clockIn, auto: true), activate: true, chime: false) } }
                } else { mark(now) }
            } else {
                store.addRows(T.workDay(now), rows, end: now, now: now)
                learn(p, rows)
                mark(now)
            }
            setCurrentFromRows(rows)
        case .discard:
            if p.staleDay {
                clockOut(p.periodEnd)
                if shouldAskClockIn { next = { [weak self] in guard let me = self else { return }; me.open(Popup(me, .clockIn, auto: true), activate: true, chime: false) } }
            } else { mark(now) }
        case .snooze:
            st.nextPromptAt = T.iso(T.addMinutes(now, Double(p.snoozeMinutes > 0 ? p.snoozeMinutes : cfg.snoozeMin)))
        case .skip:
            mark(now)
        case .idle:
            store.addIdle(T.workDay(now), start: p.periodStart, end: now, now: now)
            mark(now)
            showDay = T.workDay(now)
        case .logAndClockOut:
            guard let rows = rows else { return }
            store.addRows(T.workDay(now), rows, end: now, now: now)
            learn(p, rows)
            setCurrentFromRows(rows)
            clockOut(now)
            next = fridayPrompt(now)
        case .clockOutOnly:
            clockOut(now)
            next = fridayPrompt(now)
        case .clockIn:
            clockIn(p.startAt)
            if let sp = p.startProject { addSwitch(p.startAt, sp, nil, nil) }
            next = lastWeekPrompt(now)
        case .switchTo:
            var at = p.startAt
            if !st.clockedIn { clockIn(at); next = lastWeekPrompt(now) }
            else if let mk = T.parse(st.lastMarkAt), at < mk { at = mk }
            addSwitch(at, p.startProject, p.startNote, p.startBreak)
        case .logNow:
            next = { [weak self] in self?.showCheckIn(auto: false) }
        case .notNow:
            st.nextNagAt = T.iso(T.addMinutes(now, 120))
        case .notToday:
            st.nextNagAt = T.iso(nextMorning(now))
        case .add:
            guard let rows = rows else { return }
            store.addRows(p.day, rows, end: nil, now: now)
            showDay = p.day
        case .save:
            guard let rows = rows, let e = p.editing, let r = rows.first else { return }
            let name = store.canonical(r.name)
            let proj = store.touch(name, now)
            if let b = r.isBreak { proj.isBreak = b }
            e.project = name
            e.idle = false             // saving an idle stretch with a project makes it work
            e.minutes = r.minutes
            e.note = r.note
            showDay = p.day
        case .delete:
            if let e = p.editing {
                store.data.entries.removeAll { $0 === e }
                main?.noteDeleted(e)
            }
        case .report:
            let ws = p.weekStart
            next = { [weak self] in self?.showReport(ws) }
        case .later:
            st.reportSnoozedUntil = T.iso(nextMorning(now))
        case .cancel:
            break
        }
        if popup === p { popup = nil }
        p.close()
        afterChange()
        if let d = showDay, let m = main, m.isVisible { m.selectDay(d) }
        if let n = next { DispatchQueue.main.async(execute: n) }
    }

    private func learn(_ p: Popup, _ rows: [Row]) {
        guard let sg = p.suggestion else { return }
        learner.learn(sg.assigned, rows)
        learner.save()
    }

    private func addSwitch(_ at: Date, _ project: String?, _ note: String?, _ brk: Bool?) {
        guard let project = project, !project.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let name = store.canonical(project)
        let proj = store.touch(name, Date())
        if let b = brk { proj.isBreak = b }
        st.switches.removeAll { (T.parse($0.at) ?? .distantPast) >= at }
        st.switches.append(SwitchEvent(at: T.iso(at), project: name, note: note))
        st.current = name
        st.currentSince = T.iso(at)
    }

    private func setCurrentFromRows(_ rows: [Row]) {
        // "Current" is the work you're on; a break at the end of a stretch doesn't change it.
        let work = rows.filter { !store.isBreak($0.name) }
        guard let lastRow = work.last else { return }
        let last = store.canonical(lastRow.name)
        if last.lowercased() != (st.current ?? "").lowercased() { st.currentSince = nil }
        st.current = last
    }

    private func weekNeedsReport(_ ws: Date, _ now: Date) -> Bool {
        if !cfg.fridayReport || store.isReported(ws) || store.work(store.entriesInWeek(ws)).isEmpty { return false }
        guard let snooze = T.parse(st.reportSnoozedUntil) else { return true }
        return now >= snooze
    }

    /// Clocking out on a Friday afternoon → offer to report the week.
    private func fridayPrompt(_ now: Date) -> (() -> Void)? {
        let day = T.workDay(now)
        let ws = T.weekStart(day)
        if T.weekdayIndex(day) != 4 || T.hour(now) < 14 || !weekNeedsReport(ws, now) { return nil }
        return { [weak self] in self?.showWeekDone(ws) }
    }

    /// Clocking in while last week's report was never made → offer it.
    private func lastWeekPrompt(_ now: Date) -> (() -> Void)? {
        let prev = T.addDays(T.weekStart(T.workDay(now)), -7)
        if !weekNeedsReport(prev, now) { return nil }
        return { [weak self] in self?.showWeekDone(prev) }
    }

    func deleteEntry(_ e: Entry) {
        store.data.entries.removeAll { $0 === e }
        afterChange()
    }

    func restoreEntry(_ e: Entry) {
        if !store.data.entries.contains(where: { $0 === e }) { store.data.entries.append(e) }
        afterChange()
    }

    func afterChange() {
        safeSave()
        updateMenuBar()
        main?.refreshAll()
        if let r = report, r.isVisible { r.regenerate(markReported: false) }
        if let s = stats, s.isVisible { s.rebuild() }
    }

    private func clockIn(_ start: Date) {
        let now = Date()
        st.clockedIn = true
        st.clockInAt = T.iso(start)
        st.lastMarkAt = T.iso(start)
        var next = T.addMinutes(start, Double(cfg.intervalMin))
        if next <= now { next = T.addMinutes(now, 1) }
        st.nextPromptAt = T.iso(next)
        st.nextNagAt = nil
        st.switches.removeAll()
        awayMin = 0
    }

    private func clockOut(_ at: Date) {
        let now = Date()
        st.clockedIn = false
        st.lastMarkAt = T.iso(at)
        // Early clock-out (e.g. a long lunch): ask again in 2 hours. Otherwise: tomorrow morning.
        let early = T.hour(at) < 15 && T.workDay(at) == T.workDay(now)
        st.nextNagAt = T.iso(early ? T.addMinutes(now, 120) : nextMorning(now))
        st.switches.removeAll()
        st.currentSince = nil
        awayMin = 0
        tracker.close(at)
    }

    private func mark(_ at: Date) {
        st.lastMarkAt = T.iso(at)
        st.nextPromptAt = T.iso(T.addMinutes(at, Double(cfg.intervalMin)))
        st.switches.removeAll()
        awayMin = 0
    }

    private func nextMorning(_ now: Date) -> Date { return T.addMinutes(T.addDays(T.workDay(now), 1), 6 * 60) }

    private var shouldAskClockIn: Bool {
        if !cfg.askClockIn { return false }
        let d = T.weekdayIndex(T.workDay(Date()))
        return cfg.askWeekends || d < 5
    }

    func applySettings(oldInterval: Int) {
        if st.clockedIn && oldInterval != cfg.intervalMin {
            let mk = T.parse(st.lastMarkAt) ?? Date()
            var next = T.addMinutes(mk, Double(cfg.intervalMin))
            if next <= Date() { next = T.addMinutes(Date(), 1) }
            st.nextPromptAt = T.iso(next)
        }
        if !testMode { Platform.setOpenAtLogin(cfg.startWithWindows) }
        tracker.setExclude(cfg.activityExclude)
        if !cfg.trackActivity { tracker.close(Date()) }
        afterChange()
    }

    func clearActivity() {
        tracker.clearAll()
        learner.clear()
    }

    private func onHotkey() {
        if let p = popup { NSApp.activate(ignoringOtherApps: true); p.focusIn() } else { showSwitch() }
    }

    func sound(soft: Bool) {
        if cfg.sound && soundOn { Chime.play(soft: soft, volume: cfg.volume, dataDir: store.dir) }
    }

    var todayMinutes: Int { return store.work(store.entriesOn(T.workDay(Date()))).reduce(0) { $0 + $1.minutes } }
    var todayBreakMinutes: Int { return store.breaks(store.entriesOn(T.workDay(Date()))).reduce(0) { $0 + $1.minutes } }
    var todayIdleMinutes: Int { return store.idleOf(store.entriesOn(T.workDay(Date()))).reduce(0) { $0 + $1.minutes } }

    // MARK: windows

    private func bringUp(_ w: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        if w.isMiniaturized { w.deminiaturize(nil) }
        w.makeKeyAndOrderFront(nil)
    }

    func showMain() {
        let m: MainWindow
        if let x = main { m = x } else {
            m = MainWindow(self)
            m.centerOnActiveScreen()
            main = m
        }
        m.refreshAll()
        bringUp(m)
    }

    func showDay(_ day: Date) { showMain(); main?.selectDay(day) }

    func showReport(_ weekStart: Date) {
        let r: ReportWindow
        if let x = report { r = x } else {
            r = ReportWindow(self)
            r.centerOnActiveScreen()
            report = r
        }
        r.setWeek(weekStart)
        bringUp(r)
    }

    func showSettings() {
        if let s = settings, s.isVisible { bringUp(s); return }
        let s = SettingsWindow(self)
        s.onClose = { [weak self] in self?.settings = nil }
        settings = s
        s.centerOnActiveScreen()
        bringUp(s)
    }

    /// First launch: the welcome window, then the clock-in prompt and a pointer to the menu bar.
    func showWelcome() {
        let w = WelcomeWindow(self) { [weak self] in
            guard let me = self else { return }
            me.welcome = nil
            Toast.show(L.tr("Harvest Nudge is running"), L.tr("It lives in the menu bar, at the top of the screen. Click the clock for your week; Ctrl+Alt+H switches project from anywhere."))
            if !me.st.clockedIn { me.showClockIn(auto: false) }
        }
        welcome = w
        w.centerOnActiveScreen()
        bringUp(w)
    }

    /// The welcome window rebuilt in another language takes the old one's place.
    func replaceWelcome(_ w: WelcomeWindow) { welcome = w }

    func showStats() {
        let s: StatsWindow
        if let x = stats { s = x; s.rebuild() } else {
            s = StatsWindow(self)
            s.centerOnActiveScreen()
            stats = s
        }
        bringUp(s)
    }

    /// Switches language. Text can't be swapped in place like colors, so the week view, report and stats
    /// are rebuilt (and reopened where they were if they were showing); the menu is re-labelled.
    func setLanguage(_ code: String?) {
        L.set(code)
        if let m = main {
            let shown = m.isVisible, at = m.frame.origin, day = m.selectedDay
            main = nil; m.onClose = nil; m.orderOut(nil)
            if shown { showMain(); main?.setFrameOrigin(at); main?.selectDay(day) }
        }
        if let r = report {
            let shown = r.isVisible, at = r.frame.origin, ws = r.weekStart
            report = nil; r.onClose = nil; r.orderOut(nil)
            if shown { showReport(ws); report?.setFrameOrigin(at) }
        }
        if let s = stats {
            let shown = s.isVisible, at = s.frame.origin
            stats = nil; s.onClose = nil; s.orderOut(nil)
            if shown { showStats(); stats?.setFrameOrigin(at) }
        }
        updateMenuBar()
    }

    /// Switches the color theme and repaints every open window in place.
    func setTheme(_ name: String) {
        if Theme.current.name == name { return }
        Theme.apply(name)
        for w in [main, report, stats, settings, welcome] as [ThemedWindow?] { w?.applyTheme() }
        popup?.themeChanged()
        menu.appearance = nil
    }

    func openDataFolder() { openPath(store.dir) }

    // MARK: menu bar

    private func buildMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = Icons.menuBar(active: false)
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        rebuildMenu()
    }

    func menuWillOpen(_ menu: NSMenu) { rebuildMenu() }

    private func rebuildMenu() {
        menu.removeAllItems()
        let today = L.f("today {0}", T.hm(todayMinutes))
        var statusText: String
        if st.clockedIn {
            let since = T.parse(st.clockInAt)
            statusText = since != nil ? L.f("Clocked in since {0}", T.clock(since!)) : L.tr("Clocked in")
            statusText += "  ·  " + today
            if st.currentSince != nil, let cur = st.current { statusText += "  ·  " + L.f("on {0}", cur) }
        } else { statusText = L.tr("Clocked out") + "  ·  " + today }
        let status = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(Platform.menuItem(st.clockedIn ? L.tr("Clock out") : L.tr("Clock in")) { [weak self] in self?.toggleClock() })
        let sw = Platform.menuItem(L.tr("Switch project…"), key: "h") { [weak self] in self?.showSwitch() }
        sw.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(sw)
        menu.addItem(Platform.menuItem(st.clockedIn ? L.tr("Log time now") : L.tr("Add time to today")) { [weak self] in self?.showCheckIn(auto: false) })
        menu.addItem(NSMenuItem.separator())
        menu.addItem(Platform.menuItem(L.tr("Open week view")) { [weak self] in self?.showMain() })
        menu.addItem(Platform.menuItem(L.tr("Report the week")) { [weak self] in self?.showReport(T.weekStart(T.workDay(Date()))) })
        menu.addItem(Platform.menuItem(L.tr("Stats")) { [weak self] in self?.showStats() })
        menu.addItem(Platform.menuItem(L.tr("Settings…"), key: ",") { [weak self] in self?.showSettings() })
        menu.addItem(NSMenuItem.separator())
        menu.addItem(Platform.menuItem(L.tr("Quit Harvest Nudge"), key: "q") { [weak self] in self?.quit() })
    }

    func updateMenuBar() {
        guard let b = statusItem?.button, !shutDown else { return }
        b.image = Icons.menuBar(active: st.clockedIn)
        var text: String
        if st.clockedIn {
            text = st.currentSince != nil && st.current != nil ? L.f("On {0}", st.current!) : L.tr("Clocked in")
            if let next = T.parse(st.nextPromptAt), popup == nil { text += " · " + L.f("next check-in {0}", T.clock(next)) }
        } else { text = "Harvest Nudge — " + L.tr("clocked out") }
        b.toolTip = text
    }

    func safeSave() {
        st.lastSeenAt = T.iso(Date())
        do {
            try store.save()
            lastSave = Date()
        } catch {
            Log.error("save", error)
            if !saveErrorShown { saveErrorShown = true; Toast.show(L.tr("Harvest Nudge couldn't save"), error.localizedDescription) }
        }
    }

    func quit() {
        quitting = true
        shutdown()
        NSApp.terminate(nil)
    }

    func shutdown() {
        if shutDown { return }
        shutDown = true
        tickTimer?.invalidate()
        trackTimer?.invalidate()
        tracker.close(Date())
        safeSave()
    }

    // MARK: updates from GitHub Releases

    var available: Updates.Release?      // a newer release, when one was found
    var updateStatus = ""
    var updateBusy = false, updateInstalling = false
    var updateChanged: (() -> Void)?
    private var pendingApp: URL?

    /// Swaps in a downloaded update once no check-in is open (so nothing you're typing gets lost).
    private func installPendingUpdate() -> Bool {
        guard let app = pendingApp, popup == nil else { return false }
        pendingApp = nil
        safeSave()
        if Updates.install(app) { quit(); return true }
        updateInstalling = false
        setUpdateStatus(L.f("Couldn't update: {0}.", "install"))
        return false
    }

    /// Looks at GitHub a couple of minutes after start, then every 6 hours.
    private func maybeCheckGitHub(_ now: Date) {
        if testMode || updateBusy || updateInstalling { return }
        if now.timeIntervalSince(startedAt) < 120 { return }
        if let last = T.parse(st.updateCheckedAt), now.timeIntervalSince(last) < 6 * 3600 && last <= now { return }
        checkGitHub(manual: false)
    }

    func checkGitHub(manual: Bool) {
        if updateBusy { return }
        updateBusy = true
        setUpdateStatus(L.tr("Checking for updates…"))
        Updates.fetchLatest { [weak self] r, err in self?.onChecked(r, err, manual) }
    }

    private func onChecked(_ r: Updates.Release?, _ err: Error?, _ manual: Bool) {
        updateBusy = false
        st.updateCheckedAt = T.iso(Date())
        if let e = err {
            available = nil
            setUpdateStatus(L.tr("Couldn't reach GitHub — it'll try again later."))
            if manual { Log.error("update check", e) }
            return
        }
        guard let rel = r, rel.version > Updates.current else {
            available = nil
            setUpdateStatus(L.tr("You're on the latest version."))
            return
        }
        available = rel
        if Updates.translocated {
            setUpdateStatus(L.tr("Move Harvest Nudge to your Applications folder so it can update itself."))
            return
        }
        if cfg.autoUpdate { installUpdate() }
        else {
            setUpdateStatus(L.f("Version {0} is available.", rel.version.description))
            if !manual { Toast.show(L.f("Harvest Nudge {0} is available", rel.version.description), L.tr("Open Settings to install it.")) }
        }
    }

    /// Downloads the release; the swap happens on the next tick with no check-in open.
    func installUpdate() {
        guard let r = available, !updateBusy else { return }
        updateBusy = true
        setUpdateStatus(L.f("Downloading {0}…", r.version.description))
        Updates.download(r, into: store.dir) { [weak self] app, problem in
            guard let me = self else { return }
            me.updateBusy = false
            if let p = problem {
                me.setUpdateStatus(L.f("Couldn't update: {0}.", p))
                Log.error("update \(r.tag): \(p)")
                return
            }
            me.updateInstalling = true
            me.pendingApp = app
            me.setUpdateStatus(L.f("Installing {0} — Harvest Nudge restarts in a few seconds.", r.version.description))
        }
    }

    private func setUpdateStatus(_ s: String) {
        updateStatus = s
        updateChanged?()
    }
}

/// A small notice that slides in under the menu bar for a few seconds (the Mac stand-in for tray balloons).
enum Toast {
    private static var panel: NSPanel?
    private static var timer: Timer?

    static func show(_ title: String, _ text: String) {
        panel?.orderOut(nil)
        timer?.invalidate()
        let W: CGFloat = 340, pad: CGFloat = 16
        let content = View()
        content.backColor = { Theme.card }
        let t = Label(title, Theme.F(10, true), { Theme.text })
        t.wrap(W - pad * 2)
        t.at(pad, pad)
        let b = Label(text, Theme.F(9.5), { Theme.muted })
        b.wrap(W - pad * 2)
        b.at(pad, t.bottom + 4)
        content.addSubview(t); content.addSubview(b)
        let H = b.bottom + pad
        content.paint = { r in
            G.fillRect(Theme.fill, CGRect(x: 0, y: 0, width: r.width, height: 3))
            G.strokeRound(Theme.border, r.insetBy(dx: 0.5, dy: 0.5), 0)
        }
        let p = NSPanel(contentRect: CGRect(x: 0, y: 0, width: W, height: H), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        p.appearance = Theme.appearance
        p.contentView = content
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        p.setFrameOrigin(CGPoint(x: vf.maxX - W - 16, y: vf.maxY - H - 12))
        p.orderFrontRegardless()
        content.onClick = { _ in hide() }
        panel = p
        let tm = Timer(timeInterval: 7, repeats: false) { _ in hide() }
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
    }

    static func hide() { panel?.orderOut(nil); panel = nil; timer?.invalidate() }
}
