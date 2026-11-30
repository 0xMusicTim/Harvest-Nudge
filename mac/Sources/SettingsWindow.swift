#if canImport(AppKit)
import AppKit
#endif
import Foundation

final class SettingsWindow: ThemedWindow {
    private let app: App
    private var nInterval: Stepper!, nSnooze: Stepper!, nIdle: Stepper!, nKeep: Stepper!
    private var cSound: FlatCheck!, cStartup: FlatCheck!, cAsk: FlatCheck!, cWeekends: FlatCheck!, cTrack: FlatCheck!, cFriday: FlatCheck!, cAuto: FlatCheck!
    private var updStatus: Label!
    private var updRight: CGFloat = 0
    private var bUpd: FlatButton!
    private var tVol: Slider!
    private var projects: ProjectList!
    private var fExclude: Field!
    private var tiles: [ThemeTile] = []
    private var bLang: FlatButton!
    private var langNote: Label!
    private var titlesLbl: Label!
    private var titlesRowY: CGFloat = 0, titlesRight: CGFloat = 0
    private var bTitles: FlatButton!
    private var pendingLang: String
    private let originalTheme: String
    private var saved = false

    init(_ app: App) {
        self.app = app
        pendingLang = L.code
        originalTheme = Theme.current.name
        let colW: CGFloat = 440, gapX: CGFloat = 48, pad: CGFloat = 28, rowH: CGFloat = 44
        let W = pad * 2 + colW * 2 + gapX
        super.init(title: L.tr("Settings") + " — Harvest Nudge", size: CGSize(width: W, height: 800))
        let c = app.cfg
        let xL = pad, xR = pad + colW + gapX

        func put(_ v: NSView, _ x: CGFloat, _ y: CGFloat) { v.setFrameOrigin(CGPoint(x: x, y: y)); canvas.addSubview(v) }
        // a row label beside a control; wraps to two lines (rather than running under the control) when it's long
        func lbl(_ t: String, _ x: CGFloat, _ y: CGFloat, _ maxW: CGFloat) {
            let l = Label(t, Theme.F(10), { Theme.text })
            l.wrap(maxW)
            put(l, x, y + (34 - l.h) / 2)
        }
        func unit(_ t: String, _ ctl: NSView) {
            let l = Label(t, Theme.F(9.5), { Theme.muted })
            put(l, ctl.frame.maxX + 10, ctl.frame.minY + (ctl.frame.height - l.h) / 2)
        }
        func head(_ t: String, _ x: CGFloat, _ y: CGFloat) {
            put(Label(t.uppercased(with: L.locale), Theme.F(8.5, true), { Theme.ink }), x, y)
        }
        func note(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> Label {
            let l = Label(t, Theme.F(9), { Theme.faint })
            l.wrap(w)
            put(l, x, y)
            return l
        }

        // ---------------- title
        let mark = Wordmark(15)
        put(mark, pad, 24)
        let ttl = Label(L.tr("Settings"), Theme.F(12, true), { Theme.text })
        put(ttl, mark.right + 14, mark.y + (mark.h - ttl.h) / 2)

        // ---------------- theme picker (top right): click to try it live; Save keeps it, Cancel goes back
        var tx = W - pad
        for name in Theme.names.reversed() {
            let tile = ThemeTile(name)
            tx -= tile.w
            put(tile, tx, 16)
            tx -= 8
            tile.picked = { [weak self] n in self?.app.setTheme(n); self?.tiles.forEach { $0.needsDisplay = true } }
            tiles.append(tile)
        }
        let tl = Label(L.tr("Theme"), Theme.F(9), { Theme.faint })
        put(tl, tx - tl.w - 6, 16 + (tiles[0].h - tl.h) / 2)

        // ---------------- language: a small menu under the title; applies when you save
        let ll = Label(L.tr("Language"), Theme.F(9), { Theme.faint })
        bLang = FlatButton(L.nativeName(L.code) + "  ▾", .secondary)
        bLang.font = Theme.F(9.5); bLang.fit(10); bLang.h = 30
        put(ll, pad, 62 + (30 - ll.h) / 2)
        put(bLang, ll.right + 8, 62)
        langNote = Label(L.tr("applies when you save"), Theme.F(8.5), { Theme.faint })
        langNote.isHidden = true
        put(langNote, bLang.right + 36, 62 + (30 - langNote.h) / 2)
        bLang.action = { [weak self] in self?.showLangMenu() }
        let top: CGFloat = 108

        // ---------------- left column
        var y = top
        head(L.tr("Check-ins"), xL, y); y += 28
        let numX = xL + colW - 146 - 64
        lbl(L.tr("Check in every"), xL, y, numX - xL - 10); nInterval = Stepper(c.intervalMin, 5, 480, 5); put(nInterval, numX, y); unit(L.tr("min"), nInterval); y += rowH
        lbl(L.tr("Snooze for"), xL, y, numX - xL - 10); nSnooze = Stepper(c.snoozeMin, 1, 120, 5); put(nSnooze, numX, y); unit(L.tr("min"), nSnooze); y += rowH
        lbl(L.tr("Hold check-ins while I'm away for"), xL, y, numX - xL - 10); nIdle = Stepper(c.idleMin, 1, 120, 1); put(nIdle, numX, y); unit(L.tr("min"), nIdle); y += rowH + 4
        cAsk = FlatCheck(L.tr("Ask me to clock in (at startup, and later after \"Not now\")"), c.askClockIn); cAsk.limit(colW); put(cAsk, xL, y); y += cAsk.h + 6
        cWeekends = FlatCheck(L.tr("…on weekends too"), c.askWeekends); put(cWeekends, xL + 28, y); y += 32
        cAsk.changed = { [weak self] in guard let me = self else { return }; me.cWeekends.enabled = me.cAsk.on }
        cWeekends.enabled = cAsk.on
        cStartup = FlatCheck(L.tr("Open Harvest Nudge when I log in"), c.startWithWindows); cStartup.limit(colW); put(cStartup, xL, y); y += 48

        head(L.tr("Week report"), xL, y); y += 28
        cFriday = FlatCheck(L.tr("Offer to report the week when I clock out on Friday"), c.fridayReport); cFriday.limit(colW); put(cFriday, xL, y); y += cFriday.h + 4
        let fn = note(L.tr("If it never got reported, it asks again when you next clock in."), xL + 28, y, colW - 28); y = fn.bottom + 18

        head(L.tr("Sound"), xL, y); y += 28
        cSound = FlatCheck(L.tr("Play a chime when a check-in pops up"), c.sound); cSound.limit(colW); put(cSound, xL, y); y += cSound.h + 12
        lbl(L.tr("Volume"), xL, y, 76)
        tVol = Slider(frame: CGRect(x: 0, y: 0, width: 200, height: 28))
        tVol.lo = 5; tVol.hi = 100
        tVol.value = max(5, c.volume)
        put(tVol, xL + 80, y + (34 - tVol.h) / 2)
        let bTest = FlatButton("▶  " + L.tr("Test"), .secondary).fit(12)
        put(bTest, tVol.right + 14, y)
        bTest.action = { [weak self] in guard let me = self else { return }; Chime.play(soft: false, volume: me.tVol.value, dataDir: me.app.store.dir) }
        bTest.toolTip = L.tr("Tip: put a chime.wav in the data folder to use your own sound")
        y += 52

        head(L.tr("Updates"), xL, y); y += 28
        updStatus = Label("", Theme.F(10), { Theme.text })
        bUpd = FlatButton(L.tr("Check now"), .secondary).fit(12)
        updRight = xL + colW
        put(bUpd, updRight - bUpd.w, y)
        updStatus.frame = CGRect(x: xL, y: y, width: bUpd.x - xL - 12, height: 34)
        canvas.addSubview(updStatus)
        bUpd.action = { [weak self] in
            guard let me = self else { return }
            if me.app.available != nil && !me.app.updateBusy { me.app.installUpdate() } else { me.app.checkGitHub(manual: true) }
        }
        y += 42
        cAuto = FlatCheck(L.tr("Install updates automatically"), c.autoUpdate); cAuto.limit(colW); put(cAuto, xL, y); y += 36
        let leftBottom = y
        app.updateChanged = { [weak self] in self?.refreshUpdate() }
        refreshUpdate()

        // ---------------- right column
        y = top
        head(L.tr("Activity-based suggestions"), xR, y); y += 28
        cTrack = FlatCheck(L.tr("Suggest projects from the apps I use"), c.trackActivity); cTrack.limit(colW); put(cTrack, xR, y); y += cTrack.h + 4
        let privacy = note(L.tr("Only while you're clocked in. App names (and window titles, if you allow them) stay in the data folder on this Mac — no screenshots, nothing is sent anywhere. Suggestions learn from what you confirm."),
                           xR + 28, y, colW - 28)
        y = privacy.bottom + 10
        // window titles need Accessibility on the Mac
        titlesLbl = Label("", Theme.F(9.5), { Theme.muted })
        bTitles = FlatButton(L.tr("Allow window titles…"), .secondary)
        bTitles.font = Theme.F(9.25); bTitles.fit(10); bTitles.h = 28
        bTitles.toolTip = L.tr("Opens System Settings → Privacy & Security → Accessibility. Turn on Harvest Nudge there.")
        bTitles.action = { [weak self] in Platform.askAccessibility(); self?.refreshTitles() }
        put(bTitles, xR + colW - bTitles.w, y)
        titlesLbl.frame = CGRect(x: xR + 28, y: y, width: bTitles.x - xR - 36, height: 28)
        titlesRowY = y; titlesRight = xR + colW
        canvas.addSubview(titlesLbl)
        refreshTitles()
        y += 40
        lbl(L.tr("Never store titles from"), xR, y, 180)
        fExclude = Field(10)
        fExclude.value = c.activityExclude
        fExclude.cue = L.tr("e.g. telegram, whatsapp")
        fExclude.frame = CGRect(x: xR + 190, y: y, width: colW - 190, height: 34)
        canvas.addSubview(fExclude)
        y += rowH
        lbl(L.tr("Keep activity history for"), xR, y, 180); nKeep = Stepper(c.activityKeepDays, 1, 365, 7); put(nKeep, xR + 190, y); unit(L.tr("days"), nKeep); y += rowH
        let bClear = FlatButton(L.tr("Clear activity & learned matches"), .danger).fit(10)
        put(bClear, xR - 10, y)
        bClear.action = { [weak self, weak bClear] in
            guard let me = self else { return }
            if !Dialog.confirm(title: L.tr("Clear activity"), text: L.tr("Delete all recorded window activity and everything the suggestions have learned? Your logged time stays."), ok: L.tr("Clear")) { return }
            me.app.clearActivity()
            bClear?.title = L.tr("Cleared") + " ✓"; bClear?.enabled = false
        }
        y += 52

        head(L.tr("Projects"), xR, y)
        let phint = Label(L.tr("ticked = shown in suggestions  ·  Break = not counted as work"), Theme.F(8.5), { Theme.faint })
        phint.w = min(phint.w, colW - 110)
        put(phint, xR + colW - phint.w, y + 1)
        phint.toolTip = phint.text
        y += 28
        projects = ProjectList(frame: CGRect(x: xR, y: y, width: colW, height: 206))
        projects.load(sortedProjects())
        projects.renameRequested = { [weak self] in self?.renameSelected() }
        canvas.addSubview(projects)
        y += projects.h + 8
        let bRename = FlatButton(L.tr("Rename / merge selected…"), .ghost).fit(10)
        put(bRename, xR - 10, y)
        bRename.action = { [weak self] in self?.renameSelected() }
        y += 40
        let rightBottom = y

        // ---------------- footer
        y = max(leftBottom, rightBottom) + 4
        let sepY = y
        canvas.paint = { r in G.fillRect(Theme.bg, r); G.line(Theme.border, pad, sepY + 0.5, W - pad, sepY + 0.5) }
        y += 18
        let data = Label(L.f("Data: {0}", app.store.dir.path), Theme.F(9), { Theme.muted })
        data.w = min(data.w, colW + 180)
        data.toolTip = app.store.dir.path
        put(data, xL, y)
        let bOpen = FlatButton(L.tr("Open"), .ghost).fit(10)
        bOpen.h = 28
        put(bOpen, data.right + 4, y + (data.h - 28) / 2)
        bOpen.action = { [weak self] in self?.app.openDataFolder() }
        let hk = Label(app.hotkeyOk ? L.tr("Ctrl+Alt+H — switch project or log time from anywhere.") : L.tr("Shortcut Ctrl+Alt+H is taken by another app."), Theme.F(9), { Theme.faint })
        put(hk, xL, y + 26)

        let bSave = FlatButton(L.tr("Save"), .primary).fit(24)
        let bCancel = FlatButton(L.tr("Cancel"), .ghost).fit(14)
        put(bSave, W - pad - bSave.w, y + 4)
        put(bCancel, bSave.x - 8 - bCancel.w, y + 4)
        bSave.action = { [weak self] in self?.saveAndClose() }
        bCancel.action = { [weak self] in self?.close() }
        setContentSize(W, max(bSave.bottom, hk.bottom) + 24)
        keyHandler = { [weak self] k in if k == "esc" { self?.close(); return true }; return false }
    }

    private func sortedProjects() -> [ProjectInfo] {
        return app.store.data.projects.sorted { a, b in
            let la = a.lastUsed ?? "", lb = b.lastUsed ?? ""
            return la != lb ? la > lb : a.name < b.name
        }
    }

    private func showLangMenu() {
        let menu = NSMenu()
        menu.appearance = Theme.appearance
        for code in L.codes {
            let item = Platform.menuItem(L.nativeName(code)) { [weak self] in
                guard let me = self else { return }
                me.pendingLang = code
                me.bLang.title = L.nativeName(code) + "  ▾"; me.bLang.fit(10)
                me.langNote.x = me.bLang.right + 36
                me.langNote.isHidden = code == L.code
            }
            item.state = code == pendingLang ? .on : .off
            menu.addItem(item)
        }
        _ = menu.popUp(positioning: nil, at: CGPoint(x: 0, y: bLang.h + 2), in: bLang)
    }

    private func refreshTitles() {
        let on = Platform.accessibilityAllowed
        titlesLbl.text = on ? L.tr("Window titles: on (Accessibility allowed)") : L.tr("Window titles: off — suggestions use app names")
        titlesLbl.color = on ? { Theme.green } : { Theme.muted }
        bTitles.isHidden = on
        // the whole row when the button is hidden; wraps to two lines in longer languages
        titlesLbl.wrap((on ? titlesRight : bTitles.x - 8) - titlesLbl.x)
        titlesLbl.y = titlesRowY + (28 - titlesLbl.h) / 2
        titlesLbl.needsDisplay = true
    }

    private func renameSelected() {
        guard let name = projects.selectedName else { return }
        guard let v = Dialog.input(title: L.tr("Rename project"), prompt: L.tr("New name — use an existing name to merge the two:"), value: name),
              !Store.clean(v).isEmpty else { return }
        projects.applyTo(app.store)
        app.store.rename(name, v)
        app.afterChange()
        projects.load(sortedProjects())
    }

    private func saveAndClose() {
        let c = app.cfg
        let old = c.intervalMin
        c.intervalMin = nInterval.value
        c.snoozeMin = nSnooze.value
        c.idleMin = nIdle.value
        c.askClockIn = cAsk.on
        c.askWeekends = cWeekends.on
        c.startWithWindows = cStartup.on
        c.fridayReport = cFriday.on
        c.sound = cSound.on
        c.volume = tVol.value
        c.trackActivity = cTrack.on
        c.activityExclude = Store.clean(fExclude.value)
        c.activityKeepDays = nKeep.value
        c.theme = Theme.current.name
        c.autoUpdate = cAuto.on
        let langChanged = pendingLang != L.code
        c.language = pendingLang
        saved = true
        projects.applyTo(app.store)
        app.applySettings(oldInterval: old)
        close()
        // windows are rebuilt in the new language once this one is gone
        if langChanged { let code = pendingLang; DispatchQueue.main.async { [weak app] in app?.setLanguage(code) } }
    }

    private func refreshUpdate() {
        let v = L.f("Version {0}", Updates.current.description)
        let s = app.updateStatus.isEmpty ? L.tr("checks GitHub every few hours") : app.updateStatus
        updStatus.text = v + "  ·  " + s
        let install = app.available != nil && !app.updateBusy && !app.updateInstalling && !Updates.translocated
        bUpd.title = install ? L.f("Install {0}", app.available!.version.description) : L.tr("Check now")
        bUpd.kind = install ? .primary : .secondary
        bUpd.enabled = !app.updateBusy
        bUpd.fit(12)
        bUpd.x = updRight - bUpd.w
        updStatus.w = bUpd.x - updStatus.x - 12
        updStatus.wraps = updStatus.preferredWidth > updStatus.w     // two lines rather than "…" in longer languages
        updStatus.toolTip = updStatus.preferredWidth > updStatus.w ? updStatus.text : L.f("New versions come from {0}", Updates.repoPage.replacingOccurrences(of: "https://", with: ""))
        updStatus.needsDisplay = true
    }

    override func close() {
        app.updateChanged = nil
        // Closed without saving: put back the theme you came in with.
        if !saved && Theme.current.name != originalTheme { app.setTheme(originalTheme) }
        super.close()
    }
}

/// A small live preview of a theme, painted in that theme's own colors.
final class ThemeTile: HoverView {
    let themeName: String
    private let set: Theme.ColorSet
    var picked: ((String) -> Void)?

    init(_ name: String) {
        themeName = name
        set = Theme.get(name)
        super.init(frame: CGRect(x: 0, y: 0, width: 122, height: 72))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private var isCurrent: Bool { return Theme.current.name == themeName }

    override func mouseDown(with event: NSEvent) { if !isCurrent { picked?(themeName) } }

    override func draw(_ dirtyRect: NSRect) {
        let cs = set
        let ring: CGFloat = 3
        let outer = CGRect(x: 1, y: 1, width: w - 2.5, height: h - 2.5)
        if isCurrent { G.strokeRound(Theme.ink, outer, Theme.radius + 3, 2) }
        else if hover { G.strokeRound(Theme.borderHi, outer, Theme.radius + 3) }
        let body = CGRect(x: ring + 1, y: ring + 1, width: w - ring * 2 - 3, height: h - ring * 2 - 3)
        G.fillRound(cs.bg, body, Theme.radius)
        G.strokeRound(cs.isDark ? cs.borderHi : cs.border, body, Theme.radius)

        let x = body.minX + 9, y = body.minY + 8, ww = body.width - 18
        Brand.draw(cs.logo, x, y, 7)
        // a primary button
        let btn = CGRect(x: body.maxX - 9 - 26, y: y - 1, width: 26, height: 9)
        G.fillRound(cs.fill, btn, 2)
        if let e = cs.fillEdge { G.strokeRound(e, btn, 2) }
        // two days of bars
        let by = y + 17, bh: CGFloat = 4
        let rows: [[CGFloat]] = [[0.42, 0.20, 0.10], [0.28, 0.34, 0.12]]
        let cols = [[0, 1, -1], [0, 2, -1]]
        for r in 0..<2 {
            var bx = x
            for k in 0..<3 {
                let bw = ww * rows[r][k]
                let c = cols[r][k] < 0 ? Theme.mix(cs.bg, cs.breakColor, 0.7) : cs.palette[cols[r][k]]
                G.fillRound(c, CGRect(x: bx, y: by + CGFloat(r) * 8, width: bw - 2, height: cols[r][k] < 0 ? bh - 1 : bh), 2)
                bx += bw
            }
        }
        // name
        G.text(L.tr(cs.title), Theme.F(8.75, true), cs.text, CGRect(x: x, y: body.maxY - 22, width: ww, height: 18))
        if isCurrent {
            let d: CGFloat = 14, cx = body.maxX - 9 - d / 2, cy = body.maxY - 13
            G.dot(cs.fill, cx, cy, d / 2)
            if let e = cs.fillEdge { G.ring(e, cx, cy, d / 2) }
            G.polyline(cs.onFill, [CGPoint(x: cx - d * 0.24, y: cy + d * 0.02), CGPoint(x: cx - d * 0.05, y: cy + d * 0.2), CGPoint(x: cx + d * 0.26, y: cy - d * 0.18)], 1.6)
        }
    }
}

/// Settings project list: tick = shown in suggestions, pill = counts as a break, click to select.
final class ProjectList: HoverView {
    private struct Item { var name: String; var shown: Bool; var isBreak: Bool; var color: Int }
    private var items: [Item] = []
    private var sel = -1, hoverIdx = -1
    private var scroll: CGFloat = 0
    var renameRequested: (() -> Void)?
    private let rowH: CGFloat = 34
    private var maxScroll: CGFloat { return max(0, CGFloat(items.count) * rowH - h) }
    var selectedName: String? { return sel >= 0 && sel < items.count ? items[sel].name : nil }

    override init(frame: NSRect) { super.init(frame: frame); hand = false }
    required init?(coder: NSCoder) { fatalError("not used") }

    func load(_ ps: [ProjectInfo]) {
        let keep = selectedName
        items = ps.map { Item(name: $0.name, shown: !$0.hidden, isBreak: $0.isBreak, color: $0.color) }
        sel = keep == nil ? (items.isEmpty ? -1 : 0) : (items.firstIndex { $0.name == keep } ?? -1)
        scroll = min(scroll, maxScroll)
        needsDisplay = true
    }

    func applyTo(_ st: Store) {
        for it in items {
            if let p = st.findProject(it.name) { p.hidden = !it.shown; p.isBreak = it.isBreak }
        }
    }

    private func boxR(_ i: Int) -> CGRect { return CGRect(x: 12, y: CGFloat(i) * rowH - scroll + (rowH - 18) / 2, width: 18, height: 18) }
    private func pillR(_ i: Int) -> CGRect { return CGRect(x: w - 92, y: CGFloat(i) * rowH - scroll + (rowH - 24) / 2, width: 76, height: 24) }

    override func draw(_ dirtyRect: NSRect) {
        G.fillRound(Theme.card, bounds, Theme.radius)
        G.save(); G.clip(bounds)
        if items.isEmpty { G.text(L.tr("No projects yet."), Theme.F(9.5), Theme.muted, CGRect(x: 12, y: 0, width: w, height: rowH)) }
        for (i, it) in items.enumerated() {
            let r = CGRect(x: 0, y: CGFloat(i) * rowH - scroll, width: w, height: rowH)
            if r.maxY < 0 || r.minY > h { continue }
            let hl = CGRect(x: 4, y: r.minY + 2, width: w - 12, height: r.height - 4)
            if i == sel { G.fillRound(Theme.selected(Theme.card), hl, Theme.radius) }
            else if i == hoverIdx { G.fillRound(Theme.hover(Theme.card), hl, Theme.radius) }
            let b = boxR(i)
            G.fillRound(it.shown ? Theme.fill : Theme.field, b, 3)
            G.strokeRound(it.shown ? Theme.fillStroke : Theme.borderHi, b, 3)
            if it.shown {
                G.polyline(Theme.onFill, [CGPoint(x: b.minX + b.width * 0.24, y: b.minY + b.height * 0.52),
                                          CGPoint(x: b.minX + b.width * 0.43, y: b.minY + b.height * 0.71),
                                          CGPoint(x: b.minX + b.width * 0.77, y: b.minY + b.height * 0.31)], 2)
            }
            G.dot(it.isBreak ? Theme.breakColor : Theme.projectColor(it.color), 44, r.midY, 4)
            G.text(it.name, Theme.F(10), it.shown ? Theme.text : Theme.faint, CGRect(x: 56, y: r.minY, width: w - 56 - 104, height: r.height))
            let pr = pillR(i)
            if it.isBreak { G.fillRound(Theme.mix(Theme.card, Theme.breakColor, 0.32), pr, pr.height / 2) }
            G.strokeRound(it.isBreak ? Theme.breakColor : Theme.border, pr, pr.height / 2)
            G.text(L.tr("Break"), Theme.F(8.75), it.isBreak ? Theme.text : Theme.faint, pr, align: .center)
        }
        if maxScroll > 0 {
            let th = max(24, h * h / (CGFloat(items.count) * rowH))
            let ty = (h - th) * scroll / maxScroll
            G.fillRound(Theme.borderHi, CGRect(x: w - 5, y: ty, width: 3, height: th), 1.5)
        }
        G.restore()
    }

    private func index(at p: CGPoint) -> Int { let i = Int(floor((p.y + scroll) / rowH)); return i >= 0 && i < items.count ? i : -1 }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let i = index(at: p)
        if i != hoverIdx { hoverIdx = i; needsDisplay = true }
        if i >= 0 && (boxR(i).contains(p) || pillR(i).contains(p)) { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }
    override func hoverChanged() { if !hover { hoverIdx = -1; NSCursor.arrow.set() } }
    override func scrollWheel(with event: NSEvent) {
        if maxScroll <= 0 { return }
        let ns = max(0, min(maxScroll, scroll - wheelDelta(event, line: rowH)))
        if ns != scroll { scroll = ns; needsDisplay = true }
    }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let i = index(at: p)
        guard i >= 0 else { return }
        if event.clickCount >= 2 && !boxR(i).contains(p) && !pillR(i).contains(p) { sel = i; needsDisplay = true; renameRequested?(); return }
        if boxR(i).insetBy(dx: -4, dy: -4).contains(p) { items[i].shown = !items[i].shown }
        else if pillR(i).contains(p) { items[i].isBreak = !items[i].isBreak }
        sel = i
        needsDisplay = true
    }
}
