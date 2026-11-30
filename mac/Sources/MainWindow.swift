#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// Week view: status, week breakdown, per-project totals, day history.
final class MainWindow: ThemedWindow {
    private let app: App
    private(set) var weekStart: Date
    private(set) var selDay: Date
    private let W: CGFloat = 900, pad: CGFloat = 26
    private var stTitle: Label!, stSub: Label!, stSub2: Label!, weekLbl: Label!, weekTot: Label!, weekCap: Label!, dayLbl: Label!, dayTot: Label!
    private var bLog: FlatButton!, bSwitch: FlatButton!, bClock: FlatButton!, bPrev: FlatButton!, bNext: FlatButton!, bThis: FlatButton!
    private var bAdd: FlatButton!, bUndo: FlatButton!, bSettings: FlatButton!, bFolder: FlatButton!, bStats: FlatButton!, bReport: FlatButton!
    private var chart: WeekChart!
    private var totals: ProjectTotals!
    private var list: EntryList!
    private var mark: Wordmark!
    private var lastDeleted: Entry?
    private var undoTimer: Timer?
    private var sep1: CGFloat = 0, sep2: CGFloat = 0, sep3: CGFloat = 0, divX: CGFloat = 0, statusX: CGFloat = 0

    init(_ app: App) {
        self.app = app
        let today = T.workDay(Date())
        weekStart = T.weekStart(today)
        selDay = today
        super.init(title: "Harvest Nudge", size: CGSize(width: 900, height: 780))
        canvas.paint = { [weak self] r in self?.paintBack(r) }
        build()
        keyHandler = { [weak self] k in
            guard let me = self else { return false }
            switch k {
            case "left": me.selectDay(T.addDays(me.selDay, -1)); return true
            case "right": me.selectDay(T.addDays(me.selDay, 1)); return true
            case "pageup": me.goWeek(-1); return true
            case "pagedown": me.goWeek(1); return true
            case "esc": me.orderOut(nil); return true
            default: return false
            }
        }
    }

    private func add(_ vs: [NSView]) { for v in vs { canvas.addSubview(v) } }

    private func build() {
        // header
        stTitle = Label("", Theme.F(13, true), { Theme.text })
        stSub = Label("", Theme.F(9.5), { Theme.muted })
        stSub2 = Label("", Theme.F(9.5), { Theme.muted })
        bClock = FlatButton(L.tr("Clock in"), .primary)
        bLog = FlatButton(L.tr("Log time now"), .secondary)
        bClock.action = { [weak self] in self?.app.toggleClock() }
        bLog.action = { [weak self] in self?.app.showCheckIn(auto: false) }
        bLog.toolTip = L.tr("Open a check-in right now")
        bSwitch = FlatButton(L.tr("Switch…"), .secondary)
        bSwitch.action = { [weak self] in self?.app.showSwitch() }
        bSwitch.toolTip = L.tr("Tell it you're moving to another project") + "  (" + Platform.hotkeyName + ")"
        mark = Wordmark(17)
        add([mark, stTitle, stSub, stSub2, bClock, bLog, bSwitch])

        // week nav
        bPrev = FlatButton("‹", .ghost); bPrev.font = Theme.F(15)
        bNext = FlatButton("›", .ghost); bNext.font = Theme.F(15)
        bPrev.frame.size = CGSize(width: 34, height: 34); bNext.frame.size = CGSize(width: 34, height: 34)
        bThis = FlatButton(L.tr("This week"), .ghost); bThis.font = Theme.F(9.25); bThis.fit(10); bThis.h = 30
        weekLbl = Label("", Theme.F(13, true), { Theme.text })
        weekTot = Label("", Theme.F(15, true), { Theme.text })
        weekCap = Label(L.tr("week total"), Theme.F(9.5), { Theme.muted })
        bPrev.action = { [weak self] in self?.goWeek(-1) }
        bNext.action = { [weak self] in self?.goWeek(1) }
        bThis.action = { [weak self] in self?.selectDay(T.workDay(Date())) }
        add([bPrev, bNext, bThis, weekLbl, weekTot, weekCap])

        chart = WeekChart(store: app.store)
        chart.dayClicked = { [weak self] d in self?.selDay = d; self?.refreshWeek(); self?.refreshDay() }
        totals = ProjectTotals(store: app.store)
        totals.projectClicked = { [weak self] name, pt in self?.projectMenu(name, at: pt) }
        add([chart, totals])

        // day
        dayLbl = Label("", Theme.F(11.5, true), { Theme.text })
        dayTot = Label("", Theme.F(10), { Theme.muted })
        bAdd = FlatButton("+  " + L.tr("Add time"), .ghost); bAdd.font = Theme.F(9.5); bAdd.fit(10); bAdd.h = 30
        bUndo = FlatButton(L.tr("Entry deleted · Undo"), .ghost); bUndo.isHidden = true; bUndo.font = Theme.F(9.5); bUndo.fit(10); bUndo.h = 30
        bAdd.action = { [weak self] in guard let me = self else { return }; me.app.showManual(me.selDay) }
        bUndo.action = { [weak self] in
            guard let me = self else { return }
            if let e = me.lastDeleted { me.app.restoreEntry(e) }
            me.lastDeleted = nil; me.bUndo.isHidden = true; me.undoTimer?.invalidate()
        }
        bAdd.toolTip = L.tr("Add time to this day by hand")
        list = EntryList(store: app.store)
        list.editClicked = { [weak self] e in self?.app.showEdit(e) }
        list.deleteClicked = { [weak self] e in self?.app.deleteEntry(e); self?.noteDeleted(e) }
        add([dayLbl, dayTot, bAdd, bUndo, list])

        // footer
        bSettings = FlatButton(L.tr("Settings"), .subtle); bSettings.glyph = Glyphs.gear; bSettings.fit(12)
        bFolder = FlatButton(L.tr("Data folder"), .subtle); bFolder.glyph = Glyphs.folder; bFolder.fit(12)
        bStats = FlatButton(L.tr("Stats"), .subtle); bStats.glyph = Glyphs.bars; bStats.fit(12)
        bReport = FlatButton(L.tr("Report the week"), .primary).fit(20)
        bSettings.action = { [weak self] in self?.app.showSettings() }
        bFolder.action = { [weak self] in self?.app.openDataFolder() }
        bStats.action = { [weak self] in self?.app.showStats() }
        bReport.action = { [weak self] in guard let me = self else { return }; me.app.showReport(me.weekStart) }
        bReport.toolTip = L.tr("Builds the text report for the week shown and copies it to the clipboard")
        bFolder.toolTip = L.tr("Open the folder with data.json, reports and backups")
        bStats.toolTip = L.tr("Your time, in charts — rhythms, breaks, records and a few silly numbers")
        add([bSettings, bFolder, bStats, bReport])

        // fixed geometry
        // header: title, then two status lines. Line 1 (what's next) sits beside the buttons; line 2 (today and the
        // current project) is below them and gets the full width, so a long project name never hides the check-in time.
        let y: CGFloat = 14
        mark.at(pad - 1, 44 - mark.h / 2)
        divX = mark.right + 20
        statusX = divX + 20
        stTitle.at(statusX + 20, y)
        stTitle.h = 27
        stSub.at(statusX + 20, y + 29); stSub.h = 19
        stSub2.at(statusX + 20, y + 48); stSub2.h = 19
        sep1 = 88

        let navY = sep1 + 16
        bPrev.at(pad - 8, navY)
        let chartTop = navY + 50
        let chartW: CGFloat = 560, chartH: CGFloat = 28 + 7 * 38
        chart.frame = CGRect(x: pad - 8, y: chartTop, width: chartW + 8, height: chartH)
        totals.frame = CGRect(x: pad + chartW + 28, y: chartTop, width: W - pad * 2 - chartW - 28, height: chartH)
        sep2 = chart.bottom + 16

        let dayTop = sep2 + 14
        dayLbl.at(pad, dayTop + 4)
        list.frame = CGRect(x: pad - 8, y: dayTop + 40, width: W - pad * 2 + 16, height: 5 * 36)
        sep3 = list.bottom + 14

        let fy = sep3 + 14
        bSettings.at(pad, fy)
        bFolder.at(bSettings.right + 8, fy)
        bStats.at(bFolder.right + 8, fy)
        bReport.at(W - pad - bReport.w, fy)
        setContentSize(W, fy + bReport.h + 20)
        refreshAll()
    }

    func refreshAll() { refreshStatus(); refreshWeek(); refreshDay() }

    func refreshStatus() {
        let st = app.st
        let now = Date()
        let brkToday = app.todayBreakMinutes, idleToday = app.todayIdleMinutes
        var today = brkToday == 0 && idleToday == 0 ? L.f("Today {0} logged", T.hm(app.todayMinutes)) : L.f("Today {0} work", T.hm(app.todayMinutes))
        if brkToday > 0 { today += "  ·  " + L.f("{0} break", T.hm(brkToday)) }
        if idleToday > 0 { today += "  ·  " + L.f("{0} idle", T.hm(idleToday)) }
        if st.clockedIn {
            if let since = T.parse(st.clockInAt) {
                let at = T.workDay(since) == T.workDay(now) ? T.clock(since) : L.dow(since) + " " + T.clock(since)
                stTitle.text = L.f("Clocked in since {0}", at)
            } else { stTitle.text = L.tr("Clocked in") }
            let next = T.parse(st.nextPromptAt)
            let waiting = app.popup != nil && app.popup!.mode == .checkIn
            let nextText = waiting ? L.tr("Check-in is waiting at the top of the screen") : next != nil ? L.f("Next check-in at {0}", T.clock(next!)) : ""
            var onText = ""
            if let cur = st.current, let since = T.parse(st.currentSince) { onText = L.f("on {0} since {1}", cur, T.clock(since)) }
            stSub.text = nextText
            // the project goes last, so a very long name can only ever cut off itself
            stSub2.text = today + (onText.isEmpty ? "" : "  ·  " + onText)
            bClock.title = L.tr("Clock out"); bClock.kind = .secondary
            bLog.isHidden = false
        } else {
            stTitle.text = L.tr("Clocked out")
            stSub.text = app.cfg.intervalMin == 60 ? L.tr("Clock in to get a check-in every hour") : L.f("Clock in to get a check-in every {0} min", app.cfg.intervalMin)
            stSub2.text = today
            bClock.title = L.tr("Clock in"); bClock.kind = .primary
            bLog.isHidden = true
        }
        bClock.fit(18); bLog.fit(14); bSwitch.fit(14)
        bClock.at(W - pad - bClock.w, 24)
        bLog.at(bClock.x - 8 - bLog.w, 24)
        bSwitch.at((st.clockedIn ? bLog.x : bClock.x) - 8 - bSwitch.w, 24)
        for l in [stTitle!, stSub!, stSub2!] {
            // line 2 is below the buttons (they end at 58, it starts at 62) — it can run to the edge
            l.w = l === stSub2 ? W - pad - l.x : max(80, bSwitch.x - l.x - 14)
            l.toolTip = l.preferredWidth > l.w ? l.text : nil
            l.needsDisplay = true
        }
        canvas.needsDisplay = true
    }

    private func refreshWeek() {
        let todayWeek = T.weekStart(T.workDay(Date()))
        weekLbl.text = L.weekRange(weekStart)
        weekLbl.sizeToFit()
        let y = sep1 + 16
        weekLbl.at(bPrev.right + 4, y + (34 - weekLbl.h) / 2)
        bNext.at(weekLbl.right + 4, y)
        bThis.isHidden = weekStart == todayWeek
        bThis.at(bNext.right + 6, y + 2)
        let weekEntries = app.store.entriesInWeek(weekStart)
        let total = app.store.work(weekEntries).reduce(0) { $0 + $1.minutes }
        let brkWeek = app.store.breaks(weekEntries).reduce(0) { $0 + $1.minutes }
        let idleWeek = app.store.idleOf(weekEntries).reduce(0) { $0 + $1.minutes }
        var extra = brkWeek > 0 ? "+" + L.f("{0} breaks", T.hm(brkWeek)) : ""
        if idleWeek > 0 { extra += (brkWeek > 0 ? "  ·  " : "+") + L.f("{0} idle", T.hm(idleWeek)) }
        weekCap.text = (extra.isEmpty ? "" : extra + "    ") + L.tr("week total")
        weekCap.sizeToFit()
        weekTot.text = T.hm(total)
        weekTot.sizeToFit()
        weekTot.at(W - pad - weekTot.w, y + (34 - weekTot.h) / 2)
        weekCap.at(weekTot.x - 8 - weekCap.w, weekTot.bottom - weekCap.h - 3)
        chart.weekStart = weekStart; chart.selected = selDay; chart.today = T.workDay(Date())
        chart.needsDisplay = true
        totals.weekStart = weekStart
        totals.needsDisplay = true
    }

    private func refreshDay() {
        let items = app.store.entriesOn(selDay)
        dayLbl.text = selDay == T.workDay(Date()) ? L.f("Today, {0}", L.dayMonth(selDay)) : L.longDate(selDay)
        dayLbl.sizeToFit()
        let total = app.store.work(items).reduce(0) { $0 + $1.minutes }
        let brk = app.store.breaks(items).reduce(0) { $0 + $1.minutes }
        let idl = app.store.idleOf(items).reduce(0) { $0 + $1.minutes }
        if items.isEmpty { dayTot.text = "" } else {
            var t = brk > 0 || idl > 0 ? L.f("{0} work", T.hm(total)) : T.hm(total)
            if brk > 0 { t += "  +  " + L.f("{0} break", T.hm(brk)) }
            if idl > 0 { t += "  +  " + L.f("{0} idle", T.hm(idl)) }
            t += "  ·  " + L.p(items.count, "{0} entry", "{0} entries")
            dayTot.text = t
        }
        dayTot.sizeToFit()
        dayTot.at(dayLbl.right + 10, dayLbl.bottom - dayTot.h - 2)
        let top = sep2 + 14
        bAdd.at(W - pad - bAdd.w + 10, top)
        bUndo.at(bAdd.x - 6 - bUndo.w, top)
        list.setItems(items)
    }

    var selectedDay: Date { return selDay }

    func selectDay(_ day: Date) {
        selDay = T.startOfDay(day)
        weekStart = T.weekStart(selDay)
        refreshWeek(); refreshDay()
    }

    private func goWeek(_ d: Int) { selectDay(T.addDays(selDay, 7 * d)) }

    func noteDeleted(_ e: Entry) {
        lastDeleted = e
        bUndo.isHidden = false
        undoTimer?.invalidate()
        undoTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            self?.bUndo.isHidden = true; self?.lastDeleted = nil
        }
    }

    private func projectMenu(_ name: String, at p: CGPoint) {
        let menu = NSMenu()
        menu.appearance = Theme.appearance
        menu.addItem(Platform.menuItem(L.tr("Rename / merge…")) { [weak self] in self?.renameProject(name) })
        menu.addItem(Platform.menuItem(L.tr("Hide from suggestions")) { [weak self] in
            guard let me = self, let p = me.app.store.findProject(name) else { return }
            p.hidden = true; me.app.afterChange()
        })
        let isBrk = app.store.findProject(name)?.isBreak ?? false
        menu.addItem(Platform.menuItem(isBrk ? L.tr("Count as work") : L.tr("Count as a break")) { [weak self] in
            guard let me = self, let p = me.app.store.findProject(name) else { return }
            p.isBreak = !p.isBreak; me.app.afterChange()
        })
        _ = menu.popUp(positioning: nil, at: p, in: totals)
    }

    private func renameProject(_ name: String) {
        guard let v = Dialog.input(title: L.tr("Rename project"), prompt: L.tr("New name — use an existing name to merge the two:"), value: name) else { return }
        if Store.clean(v).isEmpty { return }
        app.store.rename(name, v)
        app.afterChange()
    }

    private func paintBack(_ r: CGRect) {
        G.fillRect(Theme.bg, r)
        for s in [sep1, sep2, sep3] { G.line(Theme.border, pad, s + 0.5, W - pad, s + 0.5) }
        G.line(Theme.border, divX + 0.5, 26, divX + 0.5, 60)
        let cx = statusX + 6, cy = (stTitle?.frame.midY ?? 27)
        let c = app.st.clockedIn ? Theme.green : Theme.faint
        G.dot(c.withAlphaComponent(0.2), cx, cy, 8)
        G.dot(c, cx, cy, 4.5)
    }
}

final class WeekChart: HoverView {
    let store: Store
    var weekStart = Date(), selected = Date(), today = Date()
    var dayClicked: ((Date) -> Void)?
    private var hoverRow = -1
    private var segs: [(CGRect, String)] = []
    private let bubble = TipBubble()

    init(store: Store) { self.store = store; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError("not used") }

    private let axisH: CGFloat = 28
    private var rowH: CGFloat { return floor((h - axisH) / 7) }

    override func draw(_ dirtyRect: NSRect) {
        segs.removeAll()
        let dayDates = (0..<7).map { T.addDays(weekStart, $0) }
        let days = dayDates.map { store.totals(store.work(store.entriesOn($0))) }
        let brks = dayDates.map { store.totals(store.breaks(store.entriesOn($0))) }
        let idles = dayDates.map { store.idleOf(store.entriesOn($0)).reduce(0) { $0 + $1.minutes } }
        var maxDay = 0
        for i in 0..<7 { maxDay = max(maxDay, days[i].reduce(0) { $0 + $1.minutes } + brks[i].reduce(0) { $0 + $1.minutes } + idles[i]) }
        var scale = max(8 * 60, maxDay)
        let step = scale <= 10 * 60 ? 120 : scale <= 16 * 60 ? 240 : 360
        scale = Int(ceil(Double(scale) / Double(step))) * step

        let totW: CGFloat = 96
        let x0: CGFloat = 92, x1 = w - totW - 22
        let grid = Theme.mix(Theme.bg, Theme.border, 0.65)
        var m = 0
        while m <= scale {
            let x = x0 + (x1 - x0) * CGFloat(m) / CGFloat(scale)
            G.line(grid, x.rounded() + 0.5, axisH - 4, x.rounded() + 0.5, h)
            let lab = L.f("{0}h", m / 60)
            let lw = G.width(lab, Theme.F(8.25))
            G.text(lab, Theme.F(8.25), Theme.faint, CGRect(x: x - lw / 2, y: 0, width: lw + 4, height: axisH - 8))
            m += step
        }

        for i in 0..<7 {
            let d = dayDates[i]
            let rowR = CGRect(x: 0, y: axisH + CGFloat(i) * rowH, width: w, height: rowH)
            let sum = days[i].reduce(0) { $0 + $1.minutes }, bsum = brks[i].reduce(0) { $0 + $1.minutes }
            let hl = CGRect(x: 0.5, y: rowR.minY + 2, width: w - 1.5, height: rowR.height - 4)
            if d == selected { G.fillRound(Theme.selected(Theme.bg), hl, Theme.radius + 2) }
            else if i == hoverRow { G.fillRound(Theme.hover(Theme.bg), hl, Theme.radius + 2) }

            let isToday = d == today
            let dc = isToday ? Theme.ink : sum + bsum > 0 ? Theme.text : Theme.muted
            G.text(L.dow(d), Theme.F(10, true), dc, CGRect(x: 12, y: rowR.minY, width: 42, height: rowR.height))
            let dn = String(T.cal.component(.day, from: d))
            if isToday {
                // today's date sits in a small filled tag (yellow on dark/light, black on MOM yellow)
                let f = Theme.F(9, true)
                let tw = max(22, G.width(dn, f) + 10)
                let tag = CGRect(x: 51, y: rowR.midY - 10, width: tw, height: 20)
                G.fillRound(Theme.fill, tag, Theme.radius)
                if let e = Theme.fillEdge { G.strokeRound(e, tag, Theme.radius) }
                G.text(dn, f, Theme.onFill, tag, align: .center)
            } else {
                G.text(dn, Theme.F(9.5), Theme.faint, CGRect(x: 52, y: rowR.minY, width: 30, height: rowR.height))
            }

            let bh: CGFloat = 14, cy = rowR.midY
            var x = x0
            for kv in days[i] {
                let ww = (x1 - x0) * CGFloat(kv.minutes) / CGFloat(scale)
                let r = CGRect(x: x, y: cy - bh / 2, width: max(1.5, ww - 2), height: bh)
                G.fillRound(Theme.projectColor(store.colorOf(kv.name)), r, min(4, r.width / 2))
                segs.append((CGRect(x: x, y: rowR.minY, width: ww, height: rowR.height), "\(kv.name)  ·  \(T.hm(kv.minutes))  (\(L.long(kv.minutes)))"))
                x += ww
            }
            // breaks: slimmer grey segments after the work
            for kv in brks[i] {
                let ww = (x1 - x0) * CGFloat(kv.minutes) / CGFloat(scale)
                let r = CGRect(x: x, y: cy - 4, width: max(1.5, ww - 2), height: 8)
                G.fillRound(Theme.mix(Theme.bg, Theme.breakColor, 0.7), r, min(4, r.width / 2))
                segs.append((CGRect(x: x, y: rowR.minY, width: ww, height: rowR.height), "\(kv.name)  ·  \(T.hm(kv.minutes))  \(L.tr("(break — not counted as work)"))"))
                x += ww
            }
            // idle: an empty outline — clocked in, nothing work-related
            if idles[i] > 0 {
                let ww = (x1 - x0) * CGFloat(idles[i]) / CGFloat(scale)
                let r = CGRect(x: x + 0.5, y: cy - 4, width: max(3, ww - 2), height: 8)
                G.strokeRound(Theme.mix(Theme.bg, Theme.breakColor, 0.8), r, min(4, r.width / 2), 1.2)
                segs.append((CGRect(x: x, y: rowR.minY, width: ww, height: rowR.height), "\(L.tr("Idle"))  ·  \(T.hm(idles[i]))  \(L.tr("(not counted)"))"))
                x += ww
            }
            let totR = CGRect(x: x1 + 8, y: rowR.minY, width: totW, height: rowR.height)
            let totText = sum > 0 ? T.hm(sum) : "—"
            G.text(totText, Theme.F(10, true), sum > 0 ? Theme.text : Theme.faint, totR, align: .right)
            if bsum > 0 {
                let ww = G.width(totText, Theme.F(10, true))
                G.text("+" + T.hm(bsum), Theme.F(8.5), Theme.faint, CGRect(x: totR.minX, y: totR.minY, width: totR.width - ww - 8, height: totR.height), align: .right)
            }
        }
    }

    private func rowAt(_ p: CGPoint) -> Int {
        if p.y < axisH || rowH <= 0 { return -1 }
        let i = Int((p.y - axisH) / rowH)
        return i >= 0 && i < 7 ? i : -1
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let r = rowAt(p)
        if r != hoverRow { hoverRow = r; needsDisplay = true }
        if let s = segs.first(where: { $0.0.contains(p) }), let host = superview {
            bubble.show(s.1, at: convert(p, to: host), in: host)
        } else { bubble.hide() }
    }
    override func hoverChanged() { if !hover { hoverRow = -1; bubble.hide(); needsDisplay = true } }
    override func mouseDown(with event: NSEvent) {
        let r = rowAt(convert(event.locationInWindow, from: nil))
        if r >= 0 { dayClicked?(T.addDays(weekStart, r)) }
    }
}

final class ProjectTotals: HoverView {
    let store: Store
    var weekStart = Date()
    var projectClicked: ((String, CGPoint) -> Void)?
    private var hits: [(CGRect, String)] = []
    private var hoverIdx = -1

    init(store: Store) {
        self.store = store
        super.init(frame: .zero)
        hand = false
        toolTip = L.tr("Click a project to rename, merge, hide it or count it as a break")
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        hits.removeAll()
        G.text(L.tr("Projects this week").uppercased(with: L.locale), Theme.F(8.25, true), Theme.faint, CGRect(x: 0, y: 0, width: w, height: 20))
        let week = store.entriesInWeek(weekStart)
        let tot = store.totals(store.work(week))
        let brk = store.totals(store.breaks(week))
        if tot.isEmpty && brk.isEmpty {
            G.text(L.tr("Nothing logged this week yet."), Theme.F(9.5), Theme.muted, CGRect(x: 0, y: 34, width: w, height: 24))
            return
        }
        let sum = max(1, tot.reduce(0) { $0 + $1.minutes })
        let rh: CGFloat = 44, brh: CGFloat = 24
        var y: CGFloat = 30
        // Work projects get the space first; the breaks list shrinks (down to just its header) to make room.
        var brkShown = min(2, brk.count), brkMore = brk.count - brkShown
        func breaksH() -> CGFloat { return brk.isEmpty ? 0 : 30 + CGFloat(brkShown + (brkMore > 0 ? 1 : 0)) * brh }
        while brkShown > 0 && CGFloat(tot.count) * rh > h - y - breaksH() { brkShown -= 1; brkMore = brk.count - brkShown }
        if brkShown == 0 && !brk.isEmpty { brkMore = 0 }
        let maxRows = max(1, Int((h - y - breaksH()) / rh))
        let shown = tot.count > maxRows ? maxRows - 1 : tot.count
        var idx = 0
        for i in 0..<shown {
            let kv = tot[i]
            let r = CGRect(x: 0, y: y, width: w, height: rh - 4)
            hits.append((r, kv.name))
            if idx == hoverIdx { G.fillRound(Theme.hover(Theme.bg), CGRect(x: r.minX - 6, y: r.minY, width: r.width + 6, height: r.height), Theme.radius) }
            let col = Theme.projectColor(store.colorOf(kv.name))
            G.dot(col, 5, y + 13, 4.5)
            G.text(kv.name, Theme.F(10, true), Theme.text, CGRect(x: 18, y: y + 3, width: w - 18 - 64, height: 20))
            G.text(T.hm(kv.minutes), Theme.F(10, true), Theme.text, CGRect(x: w - 64, y: y + 3, width: 60, height: 20), align: .right)
            let pct = Int((100.0 * Double(kv.minutes) / Double(sum)).rounded())
            let bx: CGFloat = 18, bw = w - 18 - 48
            G.fillRound(Theme.selected(Theme.bg), CGRect(x: bx, y: y + 29, width: bw, height: 4), 2)
            G.fillRound(col, CGRect(x: bx, y: y + 29, width: max(3, bw * CGFloat(kv.minutes) / CGFloat(sum)), height: 4), 2)
            G.text("\(pct)%", Theme.F(8.5), Theme.muted, CGRect(x: w - 44, y: y + 22, width: 40, height: 18), align: .right)
            y += rh
            idx += 1
        }
        if shown < tot.count {
            let rest = tot.dropFirst(shown).reduce(0) { $0 + $1.minutes }
            G.text(L.p(tot.count - shown, "+{0} more", "+{0} more") + "  ·  " + T.hm(rest), Theme.F(9.25), Theme.muted, CGRect(x: 18, y: y + 3, width: w - 18, height: 20))
            y += 26
        }
        if !brk.isEmpty {
            y += 6
            let head = "\(L.tr("Breaks").uppercased(with: L.locale))  ·  \(T.hm(brk.reduce(0) { $0 + $1.minutes }))  — \(L.tr("not counted as work"))"
            G.text(head, Theme.F(8.25, true), Theme.faint, CGRect(x: 0, y: y, width: w, height: 20))
            y += 24
            for i in 0..<brkShown {
                let kv = brk[i]
                let r = CGRect(x: 0, y: y, width: w, height: brh - 2)
                hits.append((r, kv.name))
                if idx == hoverIdx { G.fillRound(Theme.hover(Theme.bg), CGRect(x: r.minX - 6, y: r.minY, width: r.width + 6, height: r.height), Theme.radius) }
                G.dot(Theme.breakColor, 5, y + brh / 2 - 1, 3.5)
                G.text(kv.name, Theme.F(9.5), Theme.muted, CGRect(x: 18, y: y, width: w - 18 - 64, height: brh - 2))
                G.text(T.hm(kv.minutes), Theme.F(9.5), Theme.muted, CGRect(x: w - 64, y: y, width: 60, height: brh - 2), align: .right)
                y += brh
                idx += 1
            }
            if brkMore > 0 {
                let rest = brk.dropFirst(brkShown).reduce(0) { $0 + $1.minutes }
                G.text(L.p(brkMore, "+{0} more", "+{0} more") + "  ·  " + T.hm(rest), Theme.F(9), Theme.faint, CGRect(x: 18, y: y, width: w - 18, height: brh))
            }
        }
    }

    private func hitAt(_ p: CGPoint) -> Int { return hits.firstIndex { $0.0.contains(p) } ?? -1 }

    override func mouseMoved(with event: NSEvent) {
        let i = hitAt(convert(event.locationInWindow, from: nil))
        if i != hoverIdx {
            hoverIdx = i
            needsDisplay = true
            if i >= 0 { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
    }
    override func hoverChanged() { if !hover { hoverIdx = -1; NSCursor.arrow.set() } }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let i = hitAt(p)
        if i >= 0 { projectClicked?(hits[i].1, p) }
    }
}

/// Entries of one day. Click to edit, × to delete. Scrolls with the wheel / trackpad.
final class EntryList: HoverView {
    let store: Store
    var editClicked: ((Entry) -> Void)?
    var deleteClicked: ((Entry) -> Void)?
    private var items: [Entry] = []
    private var hoverIdx = -1
    private var scroll: CGFloat = 0
    private var hoverX = false

    init(store: Store) {
        self.store = store
        super.init(frame: .zero)
        hand = false
        toolTip = L.tr("Click an entry to edit it")
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private let rowH: CGFloat = 36
    private var contentH: CGFloat { return CGFloat(items.count) * rowH }
    private var maxScroll: CGFloat { return max(0, contentH - h) }

    func setItems(_ list: [Entry]) {
        items = list
        scroll = min(scroll, maxScroll)
        hoverIdx = -1
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        if maxScroll <= 0 { super.scrollWheel(with: event); return }
        let ns = max(0, min(maxScroll, scroll - wheelDelta(event, line: rowH)))
        if ns != scroll { scroll = ns; needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        if items.isEmpty {
            G.text(L.tr("Nothing logged on this day."), Theme.F(9.75), Theme.muted, CGRect(x: 8, y: 0, width: w, height: rowH))
            return
        }
        G.save(); G.clip(bounds)
        let right = maxScroll > 0 ? w - 10 : w
        for (i, it) in items.enumerated() {
            let r = CGRect(x: 0, y: CGFloat(i) * rowH - scroll, width: right, height: rowH - 2)
            if r.maxY < 0 || r.minY > h { continue }
            if i == hoverIdx { G.fillRound(Theme.hover(Theme.bg), r, Theme.radius) }
            let time = it.start != nil ? "\(it.start!)–\(it.end ?? "")" : L.tr("added by hand")
            G.text(time, Theme.F(9.5), Theme.muted, CGRect(x: r.minX + 8, y: r.minY, width: 104, height: r.height))
            let idle = it.idle, isBrk = !idle && store.isBreak(it.project), quiet = idle || isBrk
            let dx = r.minX + 124, dy = r.midY
            if idle { G.ring(Theme.breakColor, dx, dy, 3.5, 1.3) }
            else { G.dot(isBrk ? Theme.breakColor : Theme.projectColor(store.colorOf(it.project)), dx, dy, 4) }
            let nameR = CGRect(x: r.minX + 138, y: r.minY, width: r.width - 138 - 120, height: r.height)
            let name = idle ? L.tr("Idle") : it.project
            G.text(name, Theme.F(10), idle ? Theme.faint : isBrk ? Theme.muted : Theme.text, nameR)
            var nw = G.width(name, Theme.F(10)) + 10
            if quiet {
                // a little tag: filled for breaks, hollow for idle
                let tagText = idle ? L.tr("not counted") : L.tr("break")
                let tw = G.width(tagText, Theme.F(8)) + 16
                if nw + tw < nameR.width - 20 {
                    let tag = CGRect(x: nameR.minX + nw, y: r.midY - 9, width: tw, height: 18)
                    if idle { G.strokeRound(Theme.mix(Theme.bg, Theme.breakColor, 0.6), tag, 9) }
                    else { G.fillRound(Theme.mix(Theme.bg, Theme.breakColor, 0.25), tag, 9) }
                    G.text(tagText, Theme.F(8), idle ? Theme.muted : Theme.text, tag, align: .center)
                    nw += tw + 8
                }
            }
            if let note = it.note, !note.isEmpty {
                nw += 2
                if nw < nameR.width - 40 {
                    G.text("·  " + note, Theme.F(9.5), Theme.muted, CGRect(x: nameR.minX + nw, y: nameR.minY, width: nameR.width - nw, height: nameR.height))
                }
            }
            G.text(T.hm(it.minutes), Theme.F(10, !quiet), idle ? Theme.faint : quiet ? Theme.muted : Theme.text,
                   CGRect(x: r.maxX - 112, y: r.minY, width: 64, height: r.height), align: .right)
            if i == hoverIdx {
                let xr = CGRect(x: r.maxX - 40, y: r.minY + 3, width: 32, height: r.height - 6)
                if hoverX { G.fillRound(Theme.mix(Theme.hover(Theme.bg), Theme.red, 0.18), xr, Theme.radius - 1) }
                G.text("×", Theme.F(13), hoverX ? Theme.red : Theme.muted, xr, align: .center)
            }
        }
        if maxScroll > 0 {
            let trackH = h, thumbH = max(24, trackH * h / contentH)
            let thumbY = (trackH - thumbH) * scroll / maxScroll
            G.fillRound(Theme.border, CGRect(x: w - 5, y: thumbY, width: 4, height: thumbH), 2)
        }
        G.restore()
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        var i = Int(floor((p.y + scroll) / rowH))
        if i < 0 || i >= items.count { i = -1 }
        let right = maxScroll > 0 ? w - 10 : w
        let x = i >= 0 && p.x >= right - 40
        if i != hoverIdx || x != hoverX {
            hoverIdx = i; hoverX = x
            if i >= 0 { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            needsDisplay = true
        }
    }
    override func hoverChanged() { if !hover { hoverIdx = -1; hoverX = false; NSCursor.arrow.set() } }
    override func mouseDown(with event: NSEvent) {
        guard hoverIdx >= 0 && hoverIdx < items.count else { return }
        let it = items[hoverIdx]
        if hoverX { deleteClicked?(it) } else { editClicked?(it) }
    }
}
