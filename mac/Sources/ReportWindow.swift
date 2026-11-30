#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// "Report the week": everything laid out by day, and every project name, note and time
/// is its own click-to-copy chip. Tick boxes track what's already in Harvest.
final class ReportWindow: ThemedWindow {
    private let app: App
    private(set) var weekStart = Date()
    private let W: CGFloat = 660, pad: CGFloat = 24
    private var weekLbl: Label!, weekTot: Label!, weekCap: Label!, hint: Label!, status: Label!, fmtLbl: Label!
    private var bPrev: FlatButton!, bNext: FlatButton!, bHm: FlatButton!, bDec: FlatButton!, bCopyAll: FlatButton!, bFolder: FlatButton!
    private var view: ReportView!
    private var statusTimer: Timer?
    private let headerH: CGFloat = 62
    private var savedPath: URL?

    init(_ app: App) {
        self.app = app
        super.init(title: L.tr("Week report") + " — Harvest Nudge", size: CGSize(width: 660, height: 700))
        let mark = Wordmark(14)
        mark.at(pad, 22)
        let title = Label(L.tr("Week report"), Theme.F(10, true), { Theme.muted })
        title.at(mark.right + 14, mark.y + (mark.h - title.h) / 2)

        bPrev = FlatButton("‹", .ghost); bPrev.font = Theme.F(15); bPrev.frame.size = CGSize(width: 34, height: 34)
        bNext = FlatButton("›", .ghost); bNext.font = Theme.F(15); bNext.frame.size = CGSize(width: 34, height: 34)
        weekLbl = Label("", Theme.F(13, true), { Theme.text })
        weekTot = Label("", Theme.F(15, true), { Theme.text })
        weekCap = Label(L.tr("week total"), Theme.F(9.5), { Theme.muted })
        bPrev.action = { [weak self] in guard let me = self else { return }; me.setWeek(T.addDays(me.weekStart, -7)) }
        bNext.action = { [weak self] in guard let me = self else { return }; me.setWeek(T.addDays(me.weekStart, 7)) }

        hint = Label(L.tr("Click a project, note or time to copy just that.  A tick means it's in Harvest — copying a time ticks its row."), Theme.F(9), { Theme.faint })

        view = ReportView(store: app.store)
        view.copied = { [weak self] what, text in
            let short = text.count > 60 ? String(text.prefix(57)) + "…" : text
            self?.flash(L.f("Copied {0}", what) + "  “" + short + "”", { Theme.ink })
        }
        view.doneChanged = { [weak self] in self?.app.safeSave() }

        status = Label("", Theme.F(9.25), { Theme.muted })
        fmtLbl = Label(L.tr("Copy times as"), Theme.F(9), { Theme.faint })
        bHm = FlatButton("4:15", .ghost); bHm.font = Theme.F(9.25); bHm.fit(9); bHm.h = 28
        bDec = FlatButton("4.25", .ghost); bDec.font = Theme.F(9.25); bDec.fit(9); bDec.h = 28
        bHm.action = { [weak self] in self?.pickFormat(false) }
        bDec.action = { [weak self] in self?.pickFormat(true) }
        bCopyAll = FlatButton(L.tr("Copy all as text"), .secondary).fit(14)
        bFolder = FlatButton(L.tr("Reports folder"), .ghost).fit(12)
        bCopyAll.action = { [weak self] in
            guard let me = self else { return }
            if copyToClipboard(me.app.store.weekReport(me.weekStart)) { me.flash(L.tr("Copied the whole week as text"), { Theme.ink }) }
            else { me.flash(L.tr("Couldn't reach the clipboard — try again"), { Theme.amber }) }
        }
        bFolder.action = { [weak self] in
            guard let me = self else { return }
            if let p = me.savedPath, FileManager.default.fileExists(atPath: p.path) { NSWorkspace.shared.activateFileViewerSelecting([p]) }
            else { openPath(me.app.store.reportsDir) }
        }
        for v in [mark, title, bPrev, bNext, weekLbl, weekTot, weekCap, hint, view, status, fmtLbl, bHm, bDec, bCopyAll, bFolder] as [NSView] { canvas.addSubview(v) }

        bPrev.at(pad - 8, headerH)
        hint.wrap(W - pad * 2)
        hint.at(pad, headerH + 44)
        let viewTop = hint.bottom + 12
        view.frame = CGRect(x: pad - 10, y: viewTop, width: W - pad * 2 + 20, height: 500)
        let fy = view.bottom + 14
        bCopyAll.at(W - pad - bCopyAll.w, fy)
        bFolder.at(bCopyAll.x - 6 - bFolder.w, fy)
        updateFormat()
        status.at(pad, fy + (bCopyAll.h - status.h) / 2)
        setContentSize(W, fy + bCopyAll.h + 20)
        canvas.paint = { [weak self] r in
            guard let me = self else { return }
            G.fillRect(Theme.bg, r)
            G.line(Theme.border, me.pad, me.view.y - 6 + 0.5, me.W - me.pad, me.view.y - 6 + 0.5)
            G.line(Theme.border, me.pad, me.view.bottom + 6 + 0.5, me.W - me.pad, me.view.bottom + 6 + 0.5)
        }
        keyHandler = { [weak self] k in
            guard let me = self else { return false }
            switch k {
            case "left": me.setWeek(T.addDays(me.weekStart, -7)); return true
            case "right": me.setWeek(T.addDays(me.weekStart, 7)); return true
            case "up": me.view.scrollBy(-60); return true
            case "down": me.view.scrollBy(60); return true
            case "pageup": me.view.scrollBy(-me.view.h + 40); return true
            case "pagedown": me.view.scrollBy(me.view.h - 40); return true
            default: return false
            }
        }
    }

    override func applyTheme() { super.applyTheme(); view?.rebuild(); if bHm != nil { updateFormat() } }

    private func pickFormat(_ dec: Bool) {
        if dec == app.cfg.reportDecimal { return }
        app.cfg.reportDecimal = dec
        app.safeSave()
        updateFormat()
        regenerate(markReported: false)
    }

    private func updateFormat() {
        let dec = app.cfg.reportDecimal
        bHm.kind = dec ? .ghost : .secondary; bHm.font = Theme.F(9.25, !dec)
        bDec.kind = dec ? .secondary : .ghost; bDec.font = Theme.F(9.25, dec)
        bDec.at(W - pad - bDec.w, 20)
        bHm.at(bDec.x - 2 - bHm.w, 20)
        fmtLbl.at(bHm.x - 8 - fmtLbl.w, 20 + (28 - fmtLbl.h) / 2)
    }

    func setWeek(_ ws: Date) {
        weekStart = T.startOfDay(ws)
        regenerate(markReported: true)
    }

    func regenerate(markReported fresh: Bool) {
        weekLbl.text = L.weekRange(weekStart)
        weekLbl.sizeToFit()
        weekLbl.at(bPrev.right + 4, headerH + (34 - weekLbl.h) / 2)
        bNext.at(weekLbl.right + 4, headerH)
        let work = app.store.work(app.store.entriesInWeek(weekStart))
        weekTot.text = Store.dur(work.reduce(0) { $0 + $1.minutes }, app.cfg.reportDecimal)
        weekTot.sizeToFit()
        weekTot.at(W - pad - weekTot.w, headerH + (34 - weekTot.h) / 2)
        weekCap.at(weekTot.x - 8 - weekCap.w, weekTot.bottom - weekCap.h - 3)
        view.decimal = app.cfg.reportDecimal
        view.setWeek(weekStart, resetScroll: fresh)
        let empty = work.isEmpty
        bCopyAll.enabled = !empty
        savedPath = nil
        if !empty {
            let url = app.store.reportsDir.appendingPathComponent("Week of " + T.dayKey(weekStart) + ".txt")
            do {
                try app.store.weekReport(weekStart).write(to: url, atomically: true, encoding: .utf8)
                savedPath = url
            } catch { Log.error("report", error) }
            // Counts as "reported" once the week is (nearly) over: from Friday noon on.
            if fresh && Date() >= T.addMinutes(T.addDays(weekStart, 4), 12 * 60) {
                app.store.markReported(weekStart)
                app.safeSave()
            }
        }
        if statusTimer == nil { showSaved() }
        canvas.repaintAll()
    }

    private func showSaved() {
        let empty = app.store.work(app.store.entriesInWeek(weekStart)).isEmpty
        let text = empty ? L.tr("Nothing logged that week.") : savedPath != nil ? L.f("Also saved as {0}", savedPath!.lastPathComponent) : ""
        setStatus(text, { Theme.faint })
    }

    private func flash(_ text: String, _ c: @escaping () -> NSColor) {
        setStatus(text, c)
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in self?.statusTimer = nil; self?.showSaved() }
    }

    private func setStatus(_ text: String, _ c: @escaping () -> NSColor) {
        status.text = text
        status.color = c
        status.wrap(bFolder.x - pad - 10)
        status.at(pad, bCopyAll.y + (bCopyAll.h - status.h) / 2)
        status.needsDisplay = true
    }
}

/// The report body: days → projects → notes, every value a copy chip.
final class ReportView: HoverView {
    let store: Store
    var decimal = false
    var copied: ((String, String) -> Void)?     // (what, text)
    var doneChanged: (() -> Void)?
    private var weekStart = Date()
    private var scroll: CGFloat = 0, contentH: CGFloat = 0

    enum K { case dayLabel, dayTotal, name, note, time, weekHead, weekTotal, weekName, weekTime, weekPct, empty }

    final class Item {
        let kind: K
        let r: CGRect           // text box (content coordinates)
        let text: String, copy: String?, what: String?
        let font: NSFont
        let color: () -> NSColor
        let wrap: Bool, right: Bool
        var day = Date()
        var project: String?   // for rows that can be ticked
        var chip: Bool { return copy != nil }
        init(_ kind: K, _ text: String, _ copy: String?, _ what: String?, _ r: CGRect, _ font: NSFont, _ color: @escaping () -> NSColor, _ wrap: Bool, _ right: Bool) {
            self.kind = kind; self.text = text; self.copy = copy; self.what = what; self.r = r; self.font = font; self.color = color; self.wrap = wrap; self.right = right
        }
    }
    struct Check { var r: CGRect; var day: Date; var project: String }

    private var items: [Item] = []
    private var checks: [Check] = []
    private var seps: [CGFloat] = []
    private var dots: [(CGPoint, String)] = []
    private var hoverItem: Item?, flashed: Item?
    private var hoverCheck = -1
    private var flashTimer: Timer?

    init(store: Store) { self.store = store; super.init(frame: .zero); hand = false }
    required init?(coder: NSCoder) { fatalError("not used") }

    func setWeek(_ ws: Date, resetScroll: Bool) {
        weekStart = ws
        if resetScroll { scroll = 0 }
        rebuild()
    }

    private var maxScroll: CGFloat { return max(0, contentH - h) }

    func scrollBy(_ d: CGFloat) {
        let ns = max(0, min(maxScroll, scroll + d))
        if ns != scroll { scroll = ns; hoverItem = nil; needsDisplay = true }
    }

    override func layoutChildren() { rebuild() }

    func rebuild() {
        items.removeAll(); checks.removeAll(); seps.removeAll(); dots.removeAll()
        hoverItem = nil; hoverCheck = -1
        if w <= 0 { return }
        let ww = w - 26   // room for the chip highlight + scrollbar on the right
        let x0: CGFloat = 10, nameX = x0 + 52, timeW: CGFloat = 70, timeX = ww - timeW
        var y: CGFloat = 6
        var any = false
        for i in 0..<7 {
            let d = T.addDays(weekStart, i)
            let es = store.work(store.entriesOn(d))
            let tot = store.totals(es)
            if tot.isEmpty { continue }
            if any { y += 10; seps.append(y); y += 12 }
            any = true
            let dayTotal = tot.reduce(0) { $0 + $1.minutes }
            // day header
            add(.dayLabel, L.dowLong(d).uppercased(with: L.locale) + "   " + L.dayMonth(d), nil, nil,
                CGRect(x: x0, y: y, width: ww - timeW - 80, height: 28), Theme.F(9, true), { Theme.muted }, false, false)
            let lw = G.width(L.tr("day total"), Theme.F(8.5))
            add(.dayLabel, L.tr("day total"), nil, nil, CGRect(x: timeX - lw - 14, y: y, width: lw + 4, height: 28), Theme.F(8.5), { Theme.faint }, false, false)
            add(.dayTotal, Store.dur(dayTotal, decimal), Store.dur(dayTotal, decimal), L.f("{0} total", L.dowLong(d)),
                CGRect(x: timeX, y: y, width: timeW, height: 28), Theme.F(10.5, true), { Theme.text }, false, true)
            y += 34
            for kv in tot {
                let done = store.isDone(d, kv.name)
                checks.append(Check(r: CGRect(x: x0 + 4, y: y + 8, width: 18, height: 18), day: d, project: kv.name))
                dots.append((CGPoint(x: x0 + 38, y: y + 17), kv.name))
                let nameW = min(G.width(kv.name, Theme.F(10.5)) + 2, timeX - nameX - 20)
                let ni = add(.name, kv.name, kv.name, L.tr("project"), CGRect(x: nameX, y: y, width: nameW, height: 34), Theme.F(10.5), done ? { Theme.faint } : { Theme.text }, false, false)
                ni.day = d; ni.project = kv.name
                let ti = add(.time, Store.dur(kv.minutes, decimal), Store.dur(kv.minutes, decimal), L.tr("time"),
                             CGRect(x: timeX, y: y, width: timeW, height: 34), Theme.F(10.5, true), done ? { Theme.faint } : { Theme.text }, false, true)
                ti.day = d; ti.project = kv.name
                y += 34
                let notes = store.notesFor(es, kv.name)
                if !notes.isEmpty {
                    let nw = timeX - nameX - 20
                    let nh = G.wrapHeight(notes, Theme.F(9.5), nw)
                    let fitW = min(nw, G.width(notes, Theme.F(9.5)) + 2)
                    let nt = add(.note, notes, notes, L.tr("note"), CGRect(x: nameX, y: y - 4, width: fitW, height: nh + 4), Theme.F(9.5), done ? { Theme.faint } : { Theme.muted }, true, false)
                    nt.day = d; nt.project = kv.name
                    y += nh + 10
                }
            }
        }
        if !any {
            add(.empty, L.tr("Nothing logged this week."), nil, nil, CGRect(x: x0, y: 20, width: ww, height: 30), Theme.F(10), { Theme.muted }, false, false)
            contentH = 80
        } else {
            // week summary
            y += 12; seps.append(y); y += 14
            let wk = store.totals(store.work(store.entriesInWeek(weekStart)))
            let sum = wk.reduce(0) { $0 + $1.minutes }
            add(.weekHead, L.tr("Week total").uppercased(with: L.locale), nil, nil, CGRect(x: x0, y: y, width: ww - timeW, height: 28), Theme.F(9, true), { Theme.muted }, false, false)
            add(.weekTotal, Store.dur(sum, decimal), Store.dur(sum, decimal), L.tr("week total"), CGRect(x: timeX, y: y, width: timeW, height: 28), Theme.F(10.5, true), { Theme.ink }, false, true)
            y += 34
            for kv in wk {
                dots.append((CGPoint(x: x0 + 38, y: y + 15), kv.name))
                let nameW = min(G.width(kv.name, Theme.F(10)) + 2, timeX - nameX - 80)
                add(.weekName, kv.name, kv.name, L.tr("project"), CGRect(x: nameX, y: y, width: nameW, height: 30), Theme.F(10), { Theme.text }, false, false)
                let pct = Int((100.0 * Double(kv.minutes) / Double(max(1, sum))).rounded())
                add(.weekPct, "\(pct)%", nil, nil, CGRect(x: timeX - 60, y: y, width: 46, height: 30), Theme.F(9), { Theme.faint }, false, true)
                add(.weekTime, Store.dur(kv.minutes, decimal), Store.dur(kv.minutes, decimal), L.tr("time"), CGRect(x: timeX, y: y, width: timeW, height: 30), Theme.F(10, true), { Theme.text }, false, true)
                y += 30
            }
            contentH = y + 16
        }
        scroll = min(scroll, maxScroll)
        needsDisplay = true
    }

    @discardableResult
    private func add(_ kind: K, _ text: String, _ copy: String?, _ what: String?, _ r: CGRect, _ f: NSFont, _ c: @escaping () -> NSColor, _ wrap: Bool, _ right: Bool) -> Item {
        let it = Item(kind, text, copy, what, r, f, c, wrap, right)
        items.append(it)
        return it
    }

    /// Area a chip highlights / reacts to (the text box, padded; right-aligned chips hug their text).
    private func chipBox(_ it: Item) -> CGRect {
        var r = it.r
        if it.right {
            let tw = G.width(it.text, it.font)
            r = CGRect(x: r.maxX - tw, y: r.minY, width: tw, height: r.height)
        }
        if it.wrap { return r.insetBy(dx: -7, dy: -1) }
        let th = G.measure(it.text, it.font).height
        return CGRect(x: r.minX, y: r.minY + (r.height - th) / 2, width: r.width, height: th).insetBy(dx: -7, dy: -4)
    }

    override func draw(_ dirtyRect: NSRect) {
        G.save(); G.clip(bounds)
        let dy = -scroll
        for s in seps { G.line(Theme.border, 10, s + dy + 0.5, w - 16, s + dy + 0.5) }
        for d in dots { G.dot(Theme.projectColor(store.colorOf(d.1)), d.0.x, d.0.y + dy, 4) }
        for (i, c) in checks.enumerated() {
            let done = store.isDone(c.day, c.project), hot = i == hoverCheck
            let r = c.r.offsetBy(dx: 0, dy: dy)
            G.fillRound(done ? Theme.fill : Theme.field, r, 3)
            G.strokeRound(done ? Theme.fillStroke : hot ? Theme.muted : Theme.borderHi, r, 3)
            if done {
                G.polyline(Theme.onFill, [CGPoint(x: r.minX + r.width * 0.24, y: r.minY + r.height * 0.52),
                                          CGPoint(x: r.minX + r.width * 0.43, y: r.minY + r.height * 0.71),
                                          CGPoint(x: r.minX + r.width * 0.77, y: r.minY + r.height * 0.31)], 2)
            }
        }
        for it in items {
            if it.r.maxY < scroll || it.r.minY > scroll + h { continue }
            var c = it.color()
            let R = it.r.offsetBy(dx: 0, dy: dy)
            if it.chip && (it === hoverItem || it === flashed) {
                let box = chipBox(it).offsetBy(dx: 0, dy: dy)
                if it === flashed { G.fillRound(Theme.fill, box, Theme.radius); c = Theme.onFill }
                else {
                    G.fillRound(Theme.hover(Theme.bg), box, Theme.radius)
                    G.strokeRound(Theme.ink, box, Theme.radius)
                    if it.kind == .note { c = Theme.text }
                }
            }
            if it.wrap { G.wrap(it.text, it.font, c, CGRect(x: R.minX, y: R.minY + 2, width: R.width, height: R.height)) }
            else { G.text(it.text, it.font, c, R, align: it.right ? .right : .left) }
        }
        if maxScroll > 0 {
            let th = max(30, h * h / contentH)
            let ty = (h - th) * scroll / maxScroll
            G.fillRound(Theme.borderHi, CGRect(x: w - 6, y: ty, width: 4, height: th), 2)
        }
        G.restore()
    }

    private func content(_ e: NSEvent) -> CGPoint {
        let p = convert(e.locationInWindow, from: nil)
        return CGPoint(x: p.x, y: p.y + scroll)
    }

    override func mouseMoved(with event: NSEvent) {
        let p = content(event)
        let hi = items.first { $0.chip && chipBox($0).contains(p) }
        let hc = checks.firstIndex { $0.r.insetBy(dx: -6, dy: -6).contains(p) } ?? -1
        if hi !== hoverItem || hc != hoverCheck { hoverItem = hi; hoverCheck = hc; needsDisplay = true }
        if hi != nil || hc >= 0 { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }
    override func hoverChanged() { if !hover { hoverItem = nil; hoverCheck = -1; NSCursor.arrow.set() } }
    override func scrollWheel(with event: NSEvent) { scrollBy(-wheelDelta(event, line: 40)) }

    override func mouseDown(with event: NSEvent) {
        let p = content(event)
        if let c = checks.first(where: { $0.r.insetBy(dx: -6, dy: -6).contains(p) }) {
            store.setDone(c.day, c.project, !store.isDone(c.day, c.project))
            doneChanged?()
            rebuild()
            return
        }
        guard let it = items.first(where: { $0.chip && chipBox($0).contains(p) }), let text = it.copy, copyToClipboard(text) else { return }
        flashed = it
        flashTimer?.invalidate()
        flashTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: false) { [weak self] _ in self?.flashed = nil; self?.needsDisplay = true }
        copied?(it.what ?? "", text)
        // Copying a project's time is usually the last step of entering it → tick the row.
        if it.kind == .time, let proj = it.project, !store.isDone(it.day, proj) {
            store.setDone(it.day, proj, true)
            doneChanged?()
            let day = it.day
            rebuild()
            flashed = items.first { $0.kind == .time && $0.project == proj && $0.day == day }
        }
        needsDisplay = true
    }
}
