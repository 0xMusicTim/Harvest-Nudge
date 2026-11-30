#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// "Stats": a little dashboard of rhythms, breaks, records and silly numbers.
final class StatsWindow: ThemedWindow {
    private static var lastRange = StatRange.all
    private let view: StatsView
    private let bWeek: FlatButton, bMonth: FlatButton, bAll: FlatButton
    private let W: CGFloat = 1000, pad: CGFloat = 24, headerH: CGFloat = 70

    init(_ app: App) {
        // never taller than the screen; the page scrolls
        var H: CGFloat = 780
        if let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame { H = max(420, min(H, vf.height - 60)) }
        bAll = FlatButton(L.tr("All time"), .ghost)
        bMonth = FlatButton(L.p(30, "{0} day", "{0} days"), .ghost)
        bWeek = FlatButton(L.tr("This week"), .ghost)
        view = StatsView(app)
        super.init(title: L.tr("Stats") + " — Harvest Nudge", size: CGSize(width: 1000, height: H))
        let mark = Wordmark(15)
        mark.at(pad, 26)
        let title = Label(L.tr("Stats"), Theme.F(12, true), { Theme.text })
        title.at(mark.right + 14, mark.y + (mark.h - title.h) / 2)
        for b in [bAll, bMonth, bWeek] { b.font = Theme.F(9.5); b.fit(12); b.h = 32 }
        bWeek.action = { [weak self] in self?.setRange(.week) }
        bMonth.action = { [weak self] in self?.setRange(.month) }
        bAll.action = { [weak self] in self?.setRange(.all) }
        view.frame = CGRect(x: 0, y: headerH, width: W, height: H - headerH)
        for v in [mark, title, bWeek, bMonth, bAll, view] as [NSView] { canvas.addSubview(v) }
        canvas.paint = { [weak self] r in
            guard let me = self else { return }
            G.fillRect(Theme.bg, r)
            G.line(Theme.border, 0, me.headerH - 0.5, me.W, me.headerH - 0.5)
        }
        keyHandler = { [weak self] k in
            guard let me = self else { return false }
            switch k {
            case "up": me.view.scrollBy(-60); return true
            case "down": me.view.scrollBy(60); return true
            case "pageup": me.view.scrollBy(-me.view.h + 60); return true
            case "pagedown": me.view.scrollBy(me.view.h - 60); return true
            default: return false
            }
        }
        setRange(StatsWindow.lastRange)
    }

    private func setRange(_ r: StatRange) {
        StatsWindow.lastRange = r
        updateButtons()
        view.setRange(r)
    }

    private func updateButtons() {
        let bs = [bWeek, bMonth, bAll]
        let rs: [StatRange] = [.week, .month, .all]
        for i in 0..<3 {
            let on = rs[i] == StatsWindow.lastRange
            bs[i].kind = on ? .secondary : .ghost
            bs[i].font = Theme.F(9.5, on)
            bs[i].fit(12)
        }
        var x = W - pad
        for b in [bAll, bMonth, bWeek] { x -= b.w; b.at(x, 22); x -= 4 }
    }

    func rebuild() { view.recompute() }

    /// For the self-test: a range, then a place on the page (0 = top, 1 = bottom).
    func showRange(_ r: StatRange) { setRange(r) }
    func scrollTo(_ fraction: CGFloat) { view.scrollTo(fraction) }

    override func applyTheme() { super.applyTheme(); view.recompute() }
}

final class StatsView: HoverView {
    private struct Block { var r: CGRect; var paint: (CGRect) -> Void }
    private struct Hit { var r: CGRect; var tip: String?; var click: (() -> Void)? }

    private let app: App
    private var res = StatsResult()
    private var range = StatRange.all
    private var scroll: CGFloat = 0, contentH: CGFloat = 0
    private var blocks: [Block] = []
    private var hits: [Hit] = []
    private var hoverContent: CGRect?
    private let bubble = TipBubble()

    init(_ app: App) { self.app = app; super.init(frame: .zero); hand = false }
    required init?(coder: NSCoder) { fatalError("not used") }

    func setRange(_ r: StatRange) { range = r; scroll = 0; recompute() }

    func recompute() {
        let act: ((Date, Date) -> [Span])? = app.cfg.trackActivity ? { [weak self] a, b in self?.app.tracker.readRange(a, b) ?? [] } : nil
        res = StatsEngine.compute(app.store, range, now: Date(), activity: act)
        layoutBlocks()
    }

    private var maxScroll: CGFloat { return max(0, contentH - h) }

    func scrollTo(_ fraction: CGFloat) { scrollBy(fraction * maxScroll - scroll) }

    func scrollBy(_ d: CGFloat) {
        let ns = max(0, min(maxScroll, scroll + d))
        if ns != scroll { scroll = ns; bubble.hide(); needsDisplay = true }
    }

    override func layoutChildren() { layoutBlocks() }

    // MARK: layout

    private let cols = 4
    private let M: CGFloat = 24
    private let Gap: CGFloat = 14

    private func add(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ paint: @escaping (CGRect) -> Void) {
        blocks.append(Block(r: CGRect(x: x, y: y, width: w, height: h), paint: paint))
    }

    private func layoutBlocks() {
        blocks.removeAll()
        if w <= 0 { return }
        let cw = w - M * 2 - 6, x0 = M
        var y: CGFloat = 18
        let half = (cw - Gap) / 2

        add(x0, y, cw, 56) { [unowned self] r in self.paintHeadline(r) }
        y += 56 + 12
        if res.isEmpty {
            contentH = y + 20
            scroll = min(scroll, maxScroll)
            needsDisplay = true
            return
        }

        let tw = (cw - CGFloat(cols - 1) * Gap) / CGFloat(cols)
        for i in 0..<4 { add(x0 + CGFloat(i) * (tw + Gap), y, tw, 112) { [unowned self] r in self.paintHero(r, i) } }
        y += 112 + Gap

        let rows = min(14, res.days.filter { $0.timed }.count)
        if rows > 0 {
            let hh = 96 + CGFloat(rows) * 26 + 44
            add(x0, y, cw, hh) { [unowned self] r in self.paintDays(r) }
            y += hh + Gap
        }

        let pn = min(res.projects.count, 7)
        let h2 = max(58 + CGFloat(pn) * 46 + (res.projects.count > 7 ? 28 : 0) + 8, 320)
        add(x0, y, half, h2) { [unowned self] r in self.paintProjects(r) }
        add(x0 + half + Gap, y, cw - half - Gap, h2) { [unowned self] r in self.paintProfile(r) }
        y += h2 + Gap

        if !res.breaks.isEmpty {
            let bn = min(res.breaks.count, 6)
            let h3 = max(58 + 28 + CGFloat(bn) * 32 + 66, 330)
            add(x0, y, half, h3) { [unowned self] r in self.paintBreaks(r) }
            add(x0 + half + Gap, y, cw - half - Gap, h3) { [unowned self] r in self.paintHabit(r) }
            y += h3 + Gap
        }

        if !res.awards.isEmpty {
            add(x0, y, cw, 34) { r in G.text(L.tr("Hall of fame").uppercased(with: L.locale), Theme.F(8.25, true), Theme.faint, CGRect(x: r.minX + 2, y: r.minY + 10, width: r.width, height: 20)) }
            y += 34
            for (i, a) in res.awards.enumerated() {
                let col = i % cols, row = i / cols
                add(x0 + CGFloat(col) * (tw + Gap), y + CGFloat(row) * (112 + Gap), tw, 112) { [unowned self] r in self.paintAward(r, a) }
            }
            y += CGFloat((res.awards.count + cols - 1) / cols) * (112 + Gap)
        }

        add(x0, y, half, 262) { [unowned self] r in self.paintRhythm(r) }
        add(x0 + half + Gap, y, cw - half - Gap, 262) { [unowned self] r in self.paintUnits(r) }
        y += 262 + Gap

        add(x0, y, cw, 300) { [unowned self] r in self.paintScreen(r) }
        y += 300 + 8

        add(x0, y, cw, 36) { r in G.text(L.tr("Worked out on this Mac from your data folder — nothing leaves your computer."), Theme.F(8.75), Theme.faint, r, align: .center) }
        y += 36 + 12

        contentH = y
        scroll = min(scroll, maxScroll)
        needsDisplay = true
    }

    // MARK: paint

    override func draw(_ dirtyRect: NSRect) {
        hits.removeAll()
        G.save(); G.clip(bounds)
        // Blocks are laid out in content coordinates and painted at their on-screen position.
        for b in blocks {
            if b.r.maxY < scroll || b.r.minY > scroll + h { continue }
            b.paint(b.r.offsetBy(dx: 0, dy: -scroll))
        }
        if maxScroll > 0 {
            let th = max(36, h * h / max(1, contentH))
            let ty = (h - th) * scroll / max(1, maxScroll)
            G.fillRound(Theme.borderHi, CGRect(x: w - 8, y: ty, width: 5, height: th), 2)
        }
        G.restore()
    }

    private func addHit(_ r: CGRect, _ tip: String?, _ click: (() -> Void)? = nil) { hits.append(Hit(r: r, tip: tip, click: click)) }

    /// A card with a title (and an optional note on the right); returns the inner area.
    private func card(_ r: CGRect, _ title: String, _ right: String? = nil) -> CGRect {
        let rf = r.insetBy(dx: 0.5, dy: 0.5)
        G.fillRound(Theme.card, rf, Theme.radius + 2)
        G.strokeRound(Theme.border, rf, Theme.radius + 2)
        let tr = CGRect(x: r.minX + 18, y: r.minY + 14, width: r.width - 36, height: 18)
        let t = title.uppercased(with: L.locale)
        G.text(t, Theme.F(8.25, true), Theme.faint, tr)
        if let rt = right {
            let tw = G.width(t, Theme.F(8.25, true)) + 16
            G.text(rt, Theme.F(8.75), Theme.faint, CGRect(x: tr.minX + tw, y: tr.minY, width: tr.width - tw, height: tr.height), align: .right)
        }
        return CGRect(x: r.minX + 18, y: r.minY + 42, width: r.width - 36, height: r.height - 42 - 16)
    }

    private var quiet: NSColor { return Theme.mix(Theme.card, Theme.text, Theme.isDark ? 0.24 : 0.20) }
    private var grid: NSColor { return Theme.mix(Theme.card, Theme.border, Theme.isDark ? 0.7 : 0.85) }
    private func projColor(_ name: String) -> NSColor { return Theme.projectColor(app.store.colorOf(name)) }

    private func filledBar(_ r: CGRect, _ rad: CGFloat) {
        G.fillRound(Theme.fill, r, rad)
        if let e = Theme.fillEdge { G.strokeRound(e, r, rad) }
    }

    private func dashed(_ c: NSColor, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, dot: Bool = false) {
        c.setStroke()
        let p = NSBezierPath()
        p.move(to: CGPoint(x: x0, y: y0)); p.line(to: CGPoint(x: x1, y: y1))
        p.lineWidth = 1
        let pattern: [CGFloat] = dot ? [1, 2] : [4, 3]
        p.setLineDash(pattern, count: pattern.count, phase: 0)
        p.stroke()
    }

    // MARK: headline

    private func paintHeadline(_ r: CGRect) {
        G.text(StatsEngine.headline(res), Theme.F(15, true), Theme.text, CGRect(x: r.minX, y: r.minY, width: r.width, height: 30))
        let span = res.from == res.to ? L.dowDayMonth(res.from) : L.dayMonth(res.from) + " – " + L.dayMonth(res.to)
        let line = StatsEngine.funLine(res)
        let f = Theme.F(10)
        G.text(span, f, Theme.faint, CGRect(x: r.minX, y: r.minY + 32, width: r.width, height: 22))
        let sw = G.width(span, f)
        G.text("·   " + line, f, Theme.muted, CGRect(x: r.minX + sw + 10, y: r.minY + 32, width: r.width - sw - 10, height: 22))
    }

    // MARK: hero tiles

    private func paintHero(_ r: CGRect, _ i: Int) {
        var label = "", big = "", sub = ""
        switch i {
        case 0:
            label = L.tr("Work logged"); big = T.hm(res.workMin)
            if let prev = res.prevWorkMin, prev > 0 {
                let d = Double(res.workMin - prev) * 100.0 / Double(prev)
                sub = (d >= 0 ? "▲ " : "▼ ") + L.N(Int(abs(d).rounded(.toNearestOrEven))) + "% " + res.prevVs
            } else {
                sub = L.p(res.workDays, "over {0} day", "over {0} days") + " · " + L.p(res.projects.count, "{0} project", "{0} projects")
            }
        case 1:
            label = L.tr("Average day"); big = T.hm(Int(res.avgDay.rounded(.toNearestOrEven)))
            if let s = res.avgStart, let e = res.avgEnd { sub = L.f("usually {0} – {1}", StatsEngine.clock(s), StatsEngine.clock(e)) }
            else { sub = L.tr("of work per logged day") }
        case 2:
            label = L.tr("Streak"); big = res.streak == 0 ? "—" : L.p(res.streak, "{0} day", "{0} days")
            sub = res.streak == 0 ? L.tr("log some time today to start one") : L.tr("weekdays in a row, logged")
        default:
            let tot = res.workMin + res.breakMin
            label = L.tr("Breaks"); big = tot == 0 ? "—" : "\(Int((100.0 * Double(res.breakMin) / Double(tot)).rounded()))%"
            sub = res.breakCount == 0 ? L.tr("no breaks logged") : L.p(res.breakCount, "{1} over {0} break", "{1} over {0} breaks", T.hm(res.breakMin))
            if res.idleMin > 0 {
                // idle rides along when it fits; otherwise it moves to the card's tooltip
                let idle = L.f("{0} idle", T.hm(res.idleMin))
                if G.width(sub + "  ·  " + idle, Theme.F(9)) <= r.width - 36 { sub += "  ·  " + idle }
                else { addHit(r, idle + " (" + L.tr("not counted") + ")") }
            }
        }
        let rf = r.insetBy(dx: 0.5, dy: 0.5)
        G.fillRound(Theme.card, rf, Theme.radius + 2)
        if i == 0 {
            G.save()
            G.round(rf, Theme.radius + 2).addClip()
            G.fillRect(Theme.fill, CGRect(x: r.minX, y: r.minY, width: r.width, height: 3))
            G.restore()
        }
        G.strokeRound(Theme.border, rf, Theme.radius + 2)
        let x = r.minX + 18
        G.text(label.uppercased(with: L.locale), Theme.F(8.25, true), Theme.faint, CGRect(x: x, y: r.minY + 16, width: r.width - 36, height: 18))
        G.text(big, Theme.F(21, true), Theme.text, CGRect(x: x - 2, y: r.minY + 36, width: r.width - 34, height: 42))
        G.text(sub, Theme.F(9), Theme.muted, CGRect(x: x, y: r.minY + 80, width: r.width - 36, height: 20))
        if i == 2 && res.streak > 0 { addHit(r, L.tr("Counts weekdays only — weekends never break a streak. Today counts once you've logged something.")) }
        if i == 0, let prev = res.prevWorkMin { addHit(r, L.f("{0} now", T.hm(res.workMin)) + "  ·  " + T.hm(prev) + " " + res.prevLabel) }
    }

    // MARK: your days

    private func hourSpan() -> (Int, Int) {
        let timed = res.days.filter { $0.timed }
        if timed.isEmpty { return (9, 18) }
        var h0 = timed.map { $0.first! }.min()! / 60
        var h1 = (timed.map { $0.last! }.max()! + 59) / 60
        if h1 - h0 < 8 { let extra = 8 - (h1 - h0); h0 = max(0, h0 - extra / 2); h1 = h0 + 8 }
        return (h0, h1)
    }

    private func paintDays(_ r: CGRect) {
        let timed = res.days.filter { $0.timed }
        let show = Array(timed.suffix(14))
        let right = show.count < timed.count ? L.p(timed.count, "the last {1} of {0} day", "the last {1} of {0} days", show.count) : L.tr("every logged day by time of day · click one to open it")
        let inner = card(r, L.tr("Your days, side by side"), right)

        // legend
        var lx = inner.minX
        let lf = Theme.F(9)
        for p in res.projects.prefix(6) {
            let ww = G.width(p.name, lf)
            if lx + 14 + ww > inner.maxX - 90 { break }
            G.dot(projColor(p.name), lx + 4, inner.minY + 9, 4)
            G.text(p.name, lf, Theme.muted, CGRect(x: lx + 13, y: inner.minY, width: ww + 4, height: 18))
            lx += 13 + ww + 18
        }
        if res.breakMin > 0 {
            G.fillRound(Theme.mix(Theme.card, Theme.breakColor, 0.75), CGRect(x: lx, y: inner.minY + 6, width: 14, height: 6), 3)
            let bl = L.tr("Breaks")
            G.text(bl, lf, Theme.muted, CGRect(x: lx + 19, y: inner.minY, width: G.width(bl, lf) + 4, height: 18))
            lx += 19 + G.width(bl, lf) + 18
        }
        if res.idleMin > 0 {
            G.strokeRound(Theme.mix(Theme.card, Theme.breakColor, 0.8), CGRect(x: lx, y: inner.minY + 5, width: 14, height: 8), 4, 1.2)
            G.text(L.tr("Idle"), lf, Theme.muted, CGRect(x: lx + 19, y: inner.minY, width: 90, height: 18))
        }

        let (h0, h1) = hourSpan()
        let labelW: CGFloat = 92, totW: CGFloat = 58
        let tx0 = inner.minX + labelW, tx1 = inner.maxX - totW
        let span = CGFloat(h1 - h0) * 60
        func X(_ m: Int) -> CGFloat { return tx0 + (tx1 - tx0) * CGFloat(m - h0 * 60) / span }
        let axisY = inner.minY + 30, rowsY = axisY + 22, rowH: CGFloat = 26
        let rowsBottom = rowsY + CGFloat(show.count) * rowH

        // hour grid
        let af = Theme.F(8.25)
        let step = (tx1 - tx0) / CGFloat(max(1, h1 - h0)) < 34 ? 2 : 1
        for hh in h0...h1 {
            let x = X(hh * 60).rounded() + 0.5
            G.line(grid, x, rowsY - 4, x, rowsBottom)
            if (hh - h0) % step != 0 { continue }
            let lab = String(format: "%02d:00", hh % 24)
            let lw = G.width(lab, af)
            G.text(lab, af, Theme.faint, CGRect(x: x - lw / 2, y: axisY, width: lw + 2, height: 16))
        }

        for (i, d) in show.enumerated() {
            let y = rowsY + CGFloat(i) * rowH
            let today = d.day == res.today
            let dayR = CGRect(x: inner.minX - 8, y: y, width: inner.width + 16, height: rowH)
            if same(dayR.offsetBy(dx: 0, dy: scroll), hoverContent) { G.fillRound(Theme.hover(Theme.card), dayR, Theme.radius) }
            G.text(L.dow(d.day), Theme.F(9.25, true), today ? Theme.ink : Theme.text, CGRect(x: inner.minX, y: y, width: 36, height: rowH))
            let md = L.dayMonth(d.day)
            if today {
                let tf = Theme.F(8.5, true)
                let tag = CGRect(x: inner.minX + 33, y: y + rowH / 2 - 9, width: G.width(md, tf) + 12, height: 18)
                G.fillRound(Theme.fill, tag, Theme.radius)
                if let e = Theme.fillEdge { G.strokeRound(e, tag, Theme.radius) }
                G.text(md, tf, Theme.onFill, tag, align: .center)
            } else {
                G.text(md, Theme.F(9), Theme.faint, CGRect(x: inner.minX + 36, y: y, width: labelW - 40, height: rowH))
            }
            let cy = y + rowH / 2
            for s in d.segs {
                let a = X(s.from), b = X(s.to)
                let seg = s.isBreak ? CGRect(x: a, y: cy - 3, width: max(2, b - a - 1), height: 6)
                    : s.idle ? CGRect(x: a + 0.5, y: cy - 4, width: max(2, b - a - 2), height: 8)
                    : CGRect(x: a, y: cy - 6, width: max(2, b - a - 1), height: 12)
                if s.idle { G.strokeRound(Theme.mix(Theme.card, Theme.breakColor, 0.8), seg, 4, 1.2) }   // idle: hollow
                else { G.fillRound(s.isBreak ? Theme.mix(Theme.card, Theme.breakColor, 0.75) : projColor(s.project), seg, 3) }
                let what = s.idle ? L.tr("Idle") : s.project
                let kind = s.isBreak ? "  — " + L.tr("break") : s.idle ? "  — " + L.tr("not counted") : ""
                let tip = "\(what)  ·  \(StatsEngine.clock(s.from))–\(StatsEngine.clock(s.to))  (\(T.hm(s.minutes)))\(kind)" + ((s.note ?? "").isEmpty ? "" : "\n" + s.note!)
                addHit(CGRect(x: a, y: y + 2, width: max(4, b - a), height: rowH - 4), tip)
            }
            G.text(T.hm(d.work), Theme.F(9.5, true), Theme.text, CGRect(x: tx1, y: y, width: totW, height: rowH), align: .right)
            let day = d.day
            addHit(dayR, nil) { [weak self] in self?.app.showDay(day) }
        }

        // average start / finish
        if let avs = res.avgStart, let ave = res.avgEnd, show.count >= 2 {
            let xs = X(avs), xe = X(ave)
            dashed(Theme.muted, xs, rowsY - 2, xs, rowsBottom + 6)
            dashed(Theme.muted, xe, rowsY - 2, xe, rowsBottom + 6)
            let f = Theme.F(8.75)
            let a = L.f("avg start {0}", StatsEngine.clock(avs)), b = L.f("avg finish {0}", StatsEngine.clock(ave))
            let aw = G.width(a, f), bw = G.width(b, f)
            G.text(a, f, Theme.muted, CGRect(x: xs - aw / 2, y: rowsBottom + 8, width: aw + 2, height: 18))
            G.text(b, f, Theme.muted, CGRect(x: min(xe - bw / 2, inner.maxX - bw), y: rowsBottom + 8, width: bw + 2, height: 18))
        }
    }

    // MARK: projects

    private func paintProjects(_ r: CGRect) {
        let inner = card(r, L.tr("Where the hours went"), L.p(res.projects.count, "{0} project", "{0} projects"))
        let sum = max(1, res.workMin)
        var y = inner.minY
        let shown = min(7, res.projects.count)
        for i in 0..<shown {
            let p = res.projects[i]
            let col = projColor(p.name)
            G.dot(col, inner.minX + 5, y + 11, 4.5)
            G.text(p.name, Theme.F(10, true), Theme.text, CGRect(x: inner.minX + 18, y: y, width: inner.width - 18 - 70, height: 22))
            G.text(T.hm(p.minutes), Theme.F(10, true), Theme.text, CGRect(x: inner.maxX - 70, y: y, width: 70, height: 22), align: .right)
            let bx = inner.minX + 18, bw = inner.width - 18 - 118
            G.fillRound(Theme.selected(Theme.card), CGRect(x: bx, y: y + 28, width: bw, height: 5), 2.5)
            G.fillRound(col, CGRect(x: bx, y: y + 28, width: max(4, bw * CGFloat(p.minutes) / CGFloat(sum)), height: 5), 2.5)
            let pct = Int((100.0 * Double(p.minutes) / Double(sum)).rounded())
            G.text("\(pct)%  ·  " + L.p(p.days, "{0} day", "{0} days"), Theme.F(8.75), Theme.muted, CGRect(x: inner.maxX - 108, y: y + 21, width: 108, height: 18), align: .right)
            let tip = p.name + "  ·  " + L.long(p.minutes) + "\n" + L.p(p.days, "{1} entries over {0} day", "{1} entries over {0} days", p.entries) + "  ·  " + L.f("last on {0}", L.dowDayMonth(p.lastDay))
            addHit(CGRect(x: inner.minX, y: y, width: inner.width, height: 42), tip)
            y += 46
        }
        if res.projects.count > shown {
            let rest = res.projects.dropFirst(shown).reduce(0) { $0 + $1.minutes }
            G.text(L.p(res.projects.count - shown, "+{0} more", "+{0} more") + "  ·  " + T.hm(rest), Theme.F(9.25), Theme.muted, CGRect(x: inner.minX + 18, y: y, width: inner.width, height: 22))
        }
    }

    // MARK: time-of-day profile

    private func smooth(_ raw: [Double], _ b: Int) -> Double {
        return 0.25 * raw[max(0, b - 1)] + 0.5 * raw[b] + 0.25 * raw[min(raw.count - 1, b + 1)]
    }

    private func paintProfile(_ r: CGRect) {
        let inner = card(r, L.tr("When you work"), L.tr("share of days at each time"))
        if res.timedDays == 0 {
            G.text(L.tr("No timed entries in this range."), Theme.F(9.5), Theme.muted, CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: 22))
            return
        }
        let (h0, h1) = hourSpan()
        let chart = CGRect(x: inner.minX + 36, y: inner.minY + 10, width: inner.width - 40, height: inner.height - 96)
        let span = CGFloat(h1 - h0) * 60
        func X(_ m: Int) -> CGFloat { return chart.minX + chart.width * CGFloat(m - h0 * 60) / span }
        func Y(_ v: Double) -> CGFloat { return chart.maxY - chart.height * CGFloat(v) }
        let af = Theme.F(8.25)
        for v in [0.0, 0.5, 1.0] {
            G.line(grid, chart.minX, Y(v).rounded() + 0.5, chart.maxX, Y(v).rounded() + 0.5)
            G.text("\(Int(v * 100))%", af, Theme.faint, CGRect(x: inner.minX - 4, y: Y(v) - 8, width: 36, height: 16), align: .right)
        }
        let step = chart.width / CGFloat(max(1, h1 - h0)) < 30 ? 2 : 1
        var hh = h0
        while hh <= h1 {
            let lab = String(format: "%02d", hh % 24)
            let lw = G.width(lab, af)
            G.text(lab, af, Theme.faint, CGRect(x: X(hh * 60) - lw / 2, y: chart.maxY + 6, width: lw + 2, height: 16))
            hh += step
        }
        func area(_ raw: [Double], _ fill: NSColor, _ line: NSColor, _ lw: CGFloat) {
            // light smoothing (¼ ½ ¼) so 15-minute steps read as a shape, not noise
            var pts: [CGPoint] = []
            var b = h0 * 4
            while b < h1 * 4 && b < StatsResult.bins { pts.append(CGPoint(x: X(b * 15 + 7), y: Y(smooth(raw, b)))); b += 1 }
            if pts.count < 2 { return }
            let poly = NSBezierPath()
            poly.move(to: CGPoint(x: pts[0].x, y: chart.maxY))
            for p in pts { poly.line(to: p) }
            poly.line(to: CGPoint(x: pts[pts.count - 1].x, y: chart.maxY))
            poly.close()
            fill.setFill()
            poly.fill()
            G.polyline(line, pts, max(1.2, lw))
        }
        area(res.workShare, Theme.fill.withAlphaComponent(Theme.isDark ? 0.25 : 0.43), Theme.fillStroke, 2)
        area(res.breakShare, Theme.breakColor.withAlphaComponent(0.35), Theme.breakColor, 1.5)
        if let ph = res.peakHour {
            let pm = ph * 60 + 30
            var pv = 0.0
            for k in 0..<4 { pv += 0.25 * smooth(res.workShare, ph * 4 + k) }
            let px = X(pm), py = Y(pv)
            dashed(Theme.muted, px, py, px, chart.maxY, dot: true)
            G.dot(Theme.card, px, py, 5.5)
            G.dot(Theme.ink, px, py, 3.5)
        }
        // hover columns
        for hr in h0..<h1 {
            var wv = 0.0, bk = 0.0
            for k in 0..<4 where hr * 4 + k < StatsResult.bins { wv = max(wv, res.workShare[hr * 4 + k]); bk = max(bk, res.breakShare[hr * 4 + k]) }
            let wd = Int((wv * Double(res.timedDays)).rounded()), bd = Int((bk * Double(res.timedDays)).rounded())
            let tip = StatsEngine.clock(hr * 60) + "–" + StatsEngine.clock(hr * 60 + 60) + "  ·  " + L.p(res.timedDays, "working on {1} of {0} day", "working on {1} of {0} days", wd) +
                (bd > 0 ? "  ·  " + L.f("a break on {0}", bd) : "")
            addHit(CGRect(x: X(hr * 60), y: chart.minY, width: X(hr * 60 + 60) - X(hr * 60), height: chart.height), tip)
        }
        // captions
        let cy = chart.maxY + 30
        var leftW: CGFloat = 0
        var topW: CGFloat = 0
        if let ph = res.peakHour {
            let peak = L.tr("Peak hour") + "  " + StatsEngine.clock(ph * 60) + "–" + StatsEngine.clock(ph * 60 + 60)
            G.text(peak, Theme.F(10, true), Theme.text, CGRect(x: inner.minX, y: cy, width: inner.width, height: 20))
            let share = L.f("you're working then on {0}% of days", Int((res.peakShare * 100).rounded()))
            G.text(share, Theme.F(9), Theme.muted, CGRect(x: inner.minX, y: cy + 20, width: inner.width, height: 18))
            leftW = G.width(share, Theme.F(9))
            topW = G.width(peak, Theme.F(10, true))
        }
        // the break note shares the second line when there's room, otherwise it moves up beside the peak hour
        var bi = -1
        var bmax = 0.0
        for b in 0..<StatsResult.bins where res.breakShare[b] > bmax + 1e-9 { bmax = res.breakShare[b]; bi = b }
        if bi >= 0 {
            let s = L.f("Breaks cluster around {0}", StatsEngine.clock(bi * 15))
            let sw = G.width(s, Theme.F(9))
            var ly = cy + 20
            if leftW + sw + 36 > inner.width { ly = topW + sw + 36 <= inner.width ? cy + 1 : -1 }
            if ly >= 0 {
                G.fillRound(Theme.mix(Theme.card, Theme.breakColor, 0.75), CGRect(x: inner.maxX - sw - 20, y: ly + 6, width: 12, height: 6), 3)
                G.text(s, Theme.F(9), Theme.muted, CGRect(x: inner.maxX - sw - 2, y: ly, width: sw + 2, height: 18))
            }
        }
    }

    // MARK: breaks

    private func paintBreaks(_ r: CGRect) {
        let inner = card(r, L.tr("Breaks, examined"), L.p(res.breakCount, "{0} break", "{0} breaks") + "  ·  " + T.hm(res.breakMin))
        let hf = Theme.F(8, true)
        let cTot = inner.maxX - 46, cUsual = cTot - 78, cAvg = cUsual - 52, cTimes = cAvg - 52
        G.text(L.tr("Times").uppercased(with: L.locale), hf, Theme.faint, CGRect(x: cTimes, y: inner.minY, width: 46, height: 18), align: .right)
        G.text(L.tr("Avg").uppercased(with: L.locale), hf, Theme.faint, CGRect(x: cAvg, y: inner.minY, width: 44, height: 18), align: .right)
        G.text(L.tr("Usually").uppercased(with: L.locale), hf, Theme.faint, CGRect(x: cUsual, y: inner.minY, width: 64, height: 18), align: .right)
        G.text(L.tr("Total").uppercased(with: L.locale), hf, Theme.faint, CGRect(x: cTot, y: inner.minY, width: 46, height: 18), align: .right)
        var y = inner.minY + 26
        let f = Theme.F(9.75)
        for b in res.breaks.prefix(6) {
            G.dot(Theme.breakColor, inner.minX + 4, y + 13, 3.5)
            G.text(b.name, f, Theme.text, CGRect(x: inner.minX + 16, y: y, width: cTimes - inner.minX - 20, height: 26))
            G.text("\(b.count)×", f, Theme.muted, CGRect(x: cTimes, y: y, width: 46, height: 26), align: .right)
            G.text(L.f("{0}m", Int(b.avg.rounded(.toNearestOrEven))), f, Theme.muted, CGRect(x: cAvg, y: y, width: 44, height: 26), align: .right)
            G.text(b.usual.map { "~" + StatsEngine.clock($0) } ?? "—", f, Theme.muted, CGRect(x: cUsual, y: y, width: 64, height: 26), align: .right)
            G.text(T.hm(b.minutes), Theme.F(9.75, true), Theme.text, CGRect(x: cTot, y: y, width: 46, height: 26), align: .right)
            var tip = b.name + "  ·  " + L.p(b.count, "{0} time, {1} in all", "{0} times, {1} in all", L.long(b.minutes))
            if let u = b.usual {
                tip += "\n" + L.f("usually starts around {0}", StatsEngine.clock(u))
                if b.count >= 3 { tip += " " + L.f("(give or take {0})", L.long(Int((b.spread / 5).rounded(.toNearestOrEven)) * 5)) }
            }
            addHit(CGRect(x: inner.minX, y: y, width: inner.width, height: 28), tip)
            y += 32
        }
        if res.breaks.count > 6 {
            G.text(L.p(res.breaks.count - 6, "+{0} more", "+{0} more"), Theme.F(9), Theme.faint, CGRect(x: inner.minX + 16, y: y - 4, width: 120, height: 18))
        }

        // the most / least punctual
        let reg = res.breaks.filter { $0.count >= 3 && $0.usual != nil }.sorted { $0.spread < $1.spread }
        let cy = inner.maxY - 40
        G.line(grid, inner.minX, cy - 8 + 0.5, inner.maxX, cy - 8 + 0.5)
        let box = CGRect(x: inner.minX, y: cy, width: inner.width, height: 40)
        if let best = reg.first {
            let u = StatsEngine.clock(best.usual!)
            let line = best.spread <= 45
                ? L.f("Most punctual: {0} — usually {1}, give or take {2}.", best.name, u, L.long(max(5, Int((best.spread / 5).rounded(.toNearestOrEven)) * 5)))
                : L.f("None of them keep a schedule — {0} is the most regular, around {1} ± {2}.", best.name, u, L.long(Int((best.spread / 15).rounded(.toNearestOrEven)) * 15))
            G.wrap(line, Theme.F(9), Theme.muted, box)
        } else {
            G.wrap(L.tr("Log the same break a few times and its rhythm shows up here."), Theme.F(9), Theme.muted, box)
        }
    }

    // MARK: lunch o'clock

    private func paintHabit(_ r: CGRect) {
        let title = res.habitName == nil || res.habitIsLunch ? L.tr("Lunch o'clock") : L.f("{0} o'clock", res.habitName!)
        let inner = card(r, title, res.habit.isEmpty ? nil : L.p(res.habit.count, "{0} day", "{0} days"))
        guard let avg = res.habitAvg, !res.habit.isEmpty else {
            G.wrap(L.tr("Log a lunch break (anything with “lunch” in the name) on a few days and this card works out your lunch o'clock — and which way it drifts."),
                   Theme.F(9.5), Theme.muted, CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: 80))
            return
        }
        let big = StatsEngine.clock(avg)
        let bf = Theme.F(21, true)
        let bw = G.width(big, bf)
        G.text(big, bf, Theme.ink, CGRect(x: inner.minX - 2, y: inner.minY - 4, width: bw + 4, height: 40))
        G.text(L.tr("on average"), Theme.F(9), Theme.faint, CGRect(x: inner.minX + bw + 10, y: inner.minY + 2, width: 160, height: 16))
        G.text(StatsEngine.habitCaption(res), Theme.F(9.5), Theme.muted, CGRect(x: inner.minX + bw + 10, y: inner.minY + 18, width: inner.width - bw - 10, height: 18))

        let pts = res.habit
        let chart = CGRect(x: inner.minX + 44, y: inner.minY + 52, width: inner.width - 52, height: inner.height - 52 - 48)
        var lo = pts.map { $0.minute }.min()! / 60 * 60
        var hi = (pts.map { $0.minute }.max()! + 59) / 60 * 60
        if hi - lo < 180 { let p = (180 - (hi - lo)) / 60 / 2 * 60; lo -= p; hi = lo + 180 }
        let d0 = pts[0].day, d1 = pts[pts.count - 1].day
        let days = max(1.0, d1.timeIntervalSince(d0) / 86400)
        func X(_ d: Date) -> CGFloat { return chart.minX + 8 + (chart.width - 16) * CGFloat(d.timeIntervalSince(d0) / 86400 / days) }
        func Y(_ m: Double) -> CGFloat { return chart.minY + chart.height * CGFloat((m - Double(lo)) / Double(hi - lo)) }   // earlier at the top
        let af = Theme.F(8.25)
        let stepH = (hi - lo) / 60 > 6 ? 2 : 1
        var m = lo
        while m <= hi {
            let yy = Y(Double(m)).rounded() + 0.5
            G.line(grid, chart.minX, yy, chart.maxX, yy)
            G.text(StatsEngine.clock(m), af, Theme.faint, CGRect(x: inner.minX - 4, y: Y(Double(m)) - 8, width: 42, height: 16), align: .right)
            m += 60 * stepH
        }
        // date labels: first and last
        G.text(L.dayMonth(d0), af, Theme.faint, CGRect(x: chart.minX, y: chart.maxY + 4, width: 80, height: 16))
        if d1 != d0 {
            let l = L.dayMonth(d1)
            let lw = G.width(l, af)
            G.text(l, af, Theme.faint, CGRect(x: chart.maxX - lw, y: chart.maxY + 4, width: lw + 2, height: 16))
        }
        // trend
        if let slope = res.habitSlope {
            let n = Double(pts.count)
            let mx = pts.reduce(0.0) { $0 + $1.day.timeIntervalSince(d0) / 86400 } / n
            let my = pts.reduce(0.0) { $0 + Double($1.minute) } / n
            let k = slope / 7
            func at(_ t: Double) -> Double { return max(Double(lo), min(Double(hi), my + k * (t - mx))) }
            Theme.muted.setStroke()
            let p = NSBezierPath()
            p.move(to: CGPoint(x: X(d0), y: Y(at(0)))); p.line(to: CGPoint(x: X(d1), y: Y(at(days))))
            p.lineWidth = 1.5
            let dash: [CGFloat] = [5, 3]
            p.setLineDash(dash, count: dash.count, phase: 0)
            p.stroke()
        }
        // average line
        dashed(Theme.mix(Theme.card, Theme.ink, 0.45), chart.minX, Y(Double(avg)), chart.maxX, Y(Double(avg)), dot: true)
        for p in pts {
            let rr = CGFloat(3.5 + min(4, Double(p.length) / 12.0))
            let x = X(p.day), y = Y(Double(p.minute))
            G.dot(Theme.card, x, y, rr + 1.5)
            G.dot(Theme.ink, x, y, rr)
            addHit(CGRect(x: x - rr - 4, y: y - rr - 4, width: rr * 2 + 8, height: rr * 2 + 8),
                   L.dowDayMonth(p.day) + "  ·  " + StatsEngine.clock(p.minute) + "  ·  " + L.long(p.length))
        }
        G.text(StatsEngine.driftCaption(res), Theme.F(9.5), Theme.muted, CGRect(x: inner.minX, y: inner.maxY - 20, width: inner.width, height: 20))
    }

    // MARK: awards

    private func paintAward(_ r: CGRect, _ a: StatAward) {
        let rf = r.insetBy(dx: 0.5, dy: 0.5)
        G.fillRound(Theme.card, rf, Theme.radius + 2)
        G.strokeRound(Theme.border, rf, Theme.radius + 2)
        let x = r.minX + 16, w = r.width - 32
        G.text(a.title.uppercased(with: L.locale), Theme.F(8.25, true), Theme.faint, CGRect(x: x, y: r.minY + 14, width: w, height: 18))
        G.text(a.big, Theme.F(15, true), Theme.text, CGRect(x: x - 1, y: r.minY + 34, width: w, height: 30))
        G.wrap(a.detail, Theme.F(9), Theme.muted, CGRect(x: x, y: r.minY + 68, width: w, height: 36))
        addHit(r, a.title + ": " + a.big + " " + a.detail)
    }

    // MARK: rhythm

    private func paintRhythm(_ r: CGRect) {
        let inner = card(r, L.tr("Rhythm"))
        let colW = (inner.width - 24) / 2
        let left = CGRect(x: inner.minX, y: inner.minY, width: colW, height: inner.height)
        let right = CGRect(x: inner.minX + colW + 24, y: inner.minY, width: colW, height: inner.height)
        let sf = Theme.F(8.25, true)
        G.text(L.tr("Per week").uppercased(with: L.locale), sf, Theme.faint, CGRect(x: left.minX, y: left.minY - 2, width: left.width, height: 16))
        G.text(L.tr("Average by weekday").uppercased(with: L.locale), sf, Theme.faint, CGRect(x: right.minX, y: right.minY - 2, width: right.width, height: 16))
        let af = Theme.F(8.25)
        let vf = Theme.F(8.75, true)

        // per week
        let weeks = res.weeks
        let maxW = max(60, weeks.map { $0.minutes }.max() ?? 0)
        let top = left.minY + 40, bottom = left.maxY - 22
        let slot = left.width / CGFloat(max(4, weeks.count))
        let bw = min(34, slot * 0.62)
        let thisWeek = T.weekStart(res.today)
        for (i, wk) in weeks.enumerated() {
            let cx = left.minX + slot * CGFloat(i) + slot / 2
            let hh = max(2, (bottom - top) * CGFloat(wk.minutes) / CGFloat(maxW))
            let bar = CGRect(x: cx - bw / 2, y: bottom - hh, width: bw, height: hh)
            if wk.start == thisWeek { filledBar(bar, 3) } else { G.fillRound(quiet, bar, 3) }
            let v = wk.minutes > 0 ? T.hm(wk.minutes) : ""
            let vw = G.width(v, vf)
            G.text(v, vf, Theme.text, CGRect(x: cx - vw / 2, y: bar.minY - 18, width: vw + 2, height: 16))
            let l = L.dayMonth(wk.start)
            let lw = G.width(l, af)
            if slot >= lw + 4 || i == weeks.count - 1 || i % 2 == 0 {
                G.text(l, af, wk.start == thisWeek ? Theme.text : Theme.faint, CGRect(x: cx - lw / 2, y: bottom + 5, width: lw + 2, height: 16))
            }
            addHit(CGRect(x: cx - slot / 2, y: top - 20, width: slot, height: bottom - top + 40), L.f("Week of {0}", L.dayMonth(wk.start)) + "  ·  " + L.f("{0} of work", L.long(wk.minutes)))
        }

        // by weekday
        let monday = T.weekStart(res.today)
        let names = (0..<7).map { L.dow(T.addDays(monday, $0)) }
        let weekend = res.weekdayDays[5] > 0 || res.weekdayDays[6] > 0
        let n = weekend ? 7 : 5
        let maxD = max(60.0, res.weekdayAvg.prefix(n).max() ?? 0)
        let slot2 = right.width / CGFloat(n), bw2 = min(30, slot2 * 0.6)
        let todayIdx = T.weekdayIndex(res.today)
        for i in 0..<n {
            let cx = right.minX + slot2 * CGFloat(i) + slot2 / 2
            let v = res.weekdayAvg[i]
            if v > 0 {
                let hh = max(2, (bottom - top) * CGFloat(v / maxD))
                let bar = CGRect(x: cx - bw2 / 2, y: bottom - hh, width: bw2, height: hh)
                G.fillRound(quiet, bar, 3)
                let s = T.hm(Int(v.rounded(.toNearestOrEven)))
                let sw = G.width(s, vf)
                G.text(s, vf, Theme.text, CGRect(x: cx - sw / 2, y: bar.minY - 18, width: sw + 2, height: 16))
                addHit(CGRect(x: cx - slot2 / 2, y: top - 20, width: slot2, height: bottom - top + 40),
                       names[i] + "  ·  " + L.p(res.weekdayDays[i], "{1} on average, over {0} day", "{1} on average, over {0} days", L.long(Int(v.rounded(.toNearestOrEven)))))
            } else {
                G.line(grid, cx - bw2 / 2, bottom - 0.5, cx + bw2 / 2, bottom - 0.5)
            }
            let lw = G.width(names[i], af)
            G.text(names[i], af, i == todayIdx ? Theme.text : Theme.faint, CGRect(x: cx - lw / 2, y: bottom + 5, width: lw + 2, height: 16))
        }
    }

    // MARK: other units

    private func paintUnits(_ r: CGRect) {
        let inner = card(r, L.tr("In other units"))
        var lines: [(String, String)] = []
        lines.append((StatsEngine.num(Double(res.workMin) / Double(StatsEngine.trilogyMin)), L.tr("Lord of the Rings marathons — all three extended editions, back to back")))
        lines.append((StatsEngine.num(Double(res.workMin) / Double(StatsEngine.albumMin)), L.tr("albums you could have played front to back")))
        if res.breakMin > 0 {
            lines.append((StatsEngine.num(Double(res.breakMin) / Double(StatsEngine.matchMin)), L.tr("football matches' worth of breaks")))
        }
        lines.append((StatsEngine.num(Double(res.workMin) / 1440.0), L.tr("whole days of work, if you never slept")))
        var y = inner.minY
        let bf = Theme.F(15, true)
        let numW = (lines.map { G.width($0.0, bf) }.max() ?? 0) + 14
        for l in lines {
            G.text(l.0, bf, Theme.ink, CGRect(x: inner.minX, y: y, width: numW, height: 36), align: .right)
            G.wrap(l.1, Theme.F(9.5), Theme.muted, CGRect(x: inner.minX + numW + 12, y: y + 2, width: inner.width - numW - 12, height: 36))
            y += 48
        }
    }

    // MARK: screen time

    private func paintScreen(_ r: CGRect) {
        let inner = card(r, L.tr("Screen time"), L.tr("from the window log  ·  only while clocked in"))
        if res.trackedSec < 60 {
            let msg = app.cfg.trackActivity
                ? L.p(app.cfg.activityKeepDays, "No window activity recorded in this range yet. It's kept for {0} day (Settings → Activity).", "No window activity recorded in this range yet. It's kept for {0} days (Settings → Activity).")
                : L.tr("Activity-based suggestions are off, so there's no window log to look at. Turn them on in Settings to see this.")
            G.wrap(msg, Theme.F(9.5), Theme.muted, CGRect(x: inner.minX, y: inner.minY + 4, width: inner.width, height: 60))
            return
        }
        let leftW = (inner.width * 0.55).rounded(.down)
        let sf = Theme.F(8.25, true)
        G.text(L.tr("Top apps").uppercased(with: L.locale), sf, Theme.faint, CGRect(x: inner.minX, y: inner.minY - 2, width: leftW, height: 16))
        var y = inner.minY + 24
        let mx = res.apps.first?.seconds ?? 1
        let f = Theme.F(9.75)
        for (i, a) in res.apps.prefix(6).enumerated() {
            let nameW: CGFloat = 118, timeW: CGFloat = 54
            G.text(a.name, f, Theme.text, CGRect(x: inner.minX, y: y, width: nameW, height: 26))
            let bx = inner.minX + nameW + 8, bwMax = leftW - nameW - timeW - 20
            let bar = CGRect(x: bx, y: y + 8, width: max(3, bwMax * CGFloat(a.seconds / max(1, mx))), height: 10)
            if i == 0 { filledBar(bar, 3) } else { G.fillRound(quiet, bar, 3) }
            let mins = Int((a.seconds / 60).rounded(.toNearestOrEven))
            G.text(T.hm(mins), Theme.F(9.75, true), Theme.text, CGRect(x: inner.minX + leftW - timeW - 8, y: y, width: timeW, height: 26), align: .right)
            let pct = Int((100 * a.seconds / res.trackedSec).rounded(.toNearestOrEven))
            addHit(CGRect(x: inner.minX, y: y, width: leftW, height: 30), a.name + "  ·  " + L.long(mins) + "  (" + L.f("{0}% of tracked time", pct) + ")")
            y += 32
        }

        // right side
        let rx = inner.minX + leftW + 24, rw = inner.maxX - rx
        G.line(grid, rx - 12 + 0.5, inner.minY, rx - 12 + 0.5, inner.maxY)
        var ry = inner.minY - 2
        G.text(L.tr("Window switches").uppercased(with: L.locale), sf, Theme.faint, CGRect(x: rx, y: ry, width: rw, height: 16))
        G.text(L.N(res.switches), Theme.F(21, true), Theme.text, CGRect(x: rx - 2, y: ry + 16, width: rw, height: 40))
        var every = ""
        if res.switches > 0 {
            let perHour = Int((Double(res.switches) / max(0.1, res.trackedSec / 3600)).rounded(.toNearestOrEven))
            every = L.f("one every {0}", StatsView.every(res.trackedSec / Double(res.switches))) + " · " + L.f("{0} an hour", perHour)
        }
        G.text(every, Theme.F(9.25), Theme.muted, CGRect(x: rx, y: ry + 56, width: rw, height: 18))
        if let sd = res.switchiestDay {
            G.text(L.f("Switchiest day: {0} — {1}", L.dowDayMonth(sd), L.N(res.switchiestCount)), Theme.F(9.25), Theme.muted, CGRect(x: rx, y: ry + 76, width: rw, height: 18))
        }
        ry += 112
        if let tw = res.topWindow {
            G.text(L.tr("Most-seen window").uppercased(with: L.locale), sf, Theme.faint, CGRect(x: rx, y: ry, width: rw, height: 16))
            let wf = Theme.F(10, true)
            let th = min(38, G.wrapHeight(tw, wf, rw))
            G.wrap(tw, wf, Theme.text, CGRect(x: rx, y: ry + 20, width: rw, height: th + 2))
            let app = res.topWindowApp ?? ""
            let mins = Int((res.topWindowSec / 60).rounded(.toNearestOrEven))
            G.text(app + "  ·  " + T.hm(mins), Theme.F(9.25), Theme.muted, CGRect(x: rx, y: ry + 24 + th, width: rw, height: 18))
            addHit(CGRect(x: rx, y: ry, width: rw, height: 80), tw + "\n" + app + "  ·  " + L.long(mins))
        }
        G.text(L.p(res.activityDays, "{1} tracked over {0} day", "{1} tracked over {0} days", T.hm(Int((res.trackedSec / 60).rounded(.toNearestOrEven)))),
               Theme.F(8.75), Theme.faint, CGRect(x: inner.minX, y: inner.maxY - 16, width: leftW, height: 16))
    }

    static func every(_ sec: Double) -> String {
        if sec < 90 { return L.p(Int(sec.rounded(.toNearestOrEven)), "{0} second", "{0} seconds") }
        let m = (sec / 60 * 10).rounded(.toNearestOrEven) / 10
        if m == m.rounded(.down) { return L.p(Int(m), "{0} minute", "{0} minutes") }
        let nf = NumberFormatter()
        nf.locale = L.locale
        nf.minimumFractionDigits = 0
        nf.maximumFractionDigits = 1
        return L.f("{0} minutes", nf.string(from: NSNumber(value: m)) ?? String(m))
    }

    // MARK: mouse

    private var dragThumb = false
    private var dragFrom: CGFloat = 0, dragScroll: CGFloat = 0

    private func thumb() -> CGRect {
        let th = max(36, h * h / max(1, contentH))
        let ty = (h - th) * scroll / max(1, maxScroll)
        return CGRect(x: w - 8, y: ty, width: 5, height: th)
    }

    private func point(_ e: NSEvent) -> CGPoint { return convert(e.locationInWindow, from: nil) }

    private var tipText: String?
    private func hideTip() { tipText = nil; bubble.hide() }

    override func mouseMoved(with event: NSEvent) {
        let p = point(event)
        var best: Hit?
        // the most specific (smallest) hit wins: a segment over its day row
        for x in hits where x.r.contains(p) {
            if best == nil || x.r.width * x.r.height < best!.r.width * best!.r.height { best = x }
        }
        let clickable = hits.first { $0.click != nil && $0.r.contains(p) }
        if clickable != nil { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        let hc = clickable.map { $0.r.offsetBy(dx: 0, dy: scroll) }   // remembered in content coordinates
        if !same(hc, hoverContent) { hoverContent = hc; needsDisplay = true }
        if let t = best?.tip {
            tipText = t
            bubble.show(t, at: p, in: self)
        } else if tipText != nil { hideTip() }
    }
    private func same(_ a: CGRect?, _ b: CGRect?) -> Bool {
        guard let a = a, let b = b else { return a == nil && b == nil }
        return abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.width - b.width) < 0.5 && abs(a.height - b.height) < 0.5
    }

    override func hoverChanged() {
        if !hover {
            hideTip()
            if hoverContent != nil { hoverContent = nil; needsDisplay = true }
            NSCursor.arrow.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)
        _ = window?.makeFirstResponder(self)
        if maxScroll > 0 {
            let t = thumb()
            if CGRect(x: t.minX - 6, y: 0, width: t.width + 12, height: h).contains(p) {
                if !t.contains(p) { scrollBy(p.y < t.minY ? -h + 60 : h - 60) }
                else { dragThumb = true; dragFrom = p.y; dragScroll = scroll; needsDisplay = true }
                return
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragThumb else { return }
        let p = point(event)
        let t = thumb()
        let per = maxScroll / max(1, h - t.height)
        let ns = max(0, min(maxScroll, dragScroll + (p.y - dragFrom) * per))
        if ns != scroll { scroll = ns; hideTip(); needsDisplay = true }
    }

    override func mouseUp(with event: NSEvent) {
        if dragThumb { dragThumb = false; needsDisplay = true; return }
        let p = point(event)
        if let c = hits.first(where: { $0.click != nil && $0.r.contains(p) }) { hideTip(); c.click!() }
    }

    override func scrollWheel(with event: NSEvent) { scrollBy(-wheelDelta(event, line: 40)) }

    override var acceptsFirstResponder: Bool { return true }
}
