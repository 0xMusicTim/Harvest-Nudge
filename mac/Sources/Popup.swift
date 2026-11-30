#if canImport(AppKit)
import AppKit
#endif
import Foundation

enum PopupMode { case checkIn, clockOut, clockIn, recover, manual, edit, switchTo, weekDone }
enum PopupAction {
    case log, snooze, skip, clockOutOnly, logAndClockOut, clockIn, notNow, notToday, discard
    case add, save, delete, cancel, switchTo, logNow, report, later, idle
}

/// The panel that drops in at the top of the screen: check-ins, switching, clock in/out, manual add, edit, week reminder.
/// It floats above other apps without taking focus from them until you click into it.
final class PopupPanel: NSPanel {
    weak var popup: Popup?
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return false }
    override func cancelOperation(_ sender: Any?) { popup?.handleKey("esc") }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 { popup?.handleKey("enter"); return }
        if event.keyCode == 53 { popup?.handleKey("esc"); return }
        super.keyDown(with: event)
    }
}

final class Popup {
    private let app: App
    let mode: PopupMode
    let auto: Bool
    let panel: PopupPanel
    private let canvas = View()

    // inputs (set by App before build)
    var periodStart = Date(), periodEnd = Date()
    var day = Date()
    var editing: Entry?
    var staleDay = false
    var awayLen: TimeInterval = 0
    var awayMin = 0
    var suggestion: Suggestion?
    var weekStart = Date()

    // outputs / state
    var startAt = Date()          // clock-in time, or when the switch happened
    var startProject: String?     // optional project when clocking in / the switch target
    var startNote: String?
    var startBreak: Bool?
    var snoozeMinutes: Int
    var interacted = false
    var lastNudge = Date()
    private(set) var shownAt = Date()
    private(set) var isClosed = false

    private var awayExcluded = false, minutesTouched = false, closing = false, suppressSugg = false
    private var errorShown = false, suggShown = false, seenShown = false
    private var pulse = 0
    private var pulseTimer: Timer?

    private let W: CGFloat = 580, pad: CGFloat = 22, rowH: CGFloat = 36, noteH: CGFloat = 30
    private var title: Label!, sub: Label!, status: Label!
    private var startLbl: Label?, startHint: Label?, basisLbl: Label?
    private var brand: Wordmark!
    private var awayBtn: FlatButton?, awayBreakBtn: FlatButton?, addRow: FlatButton?, startMinus: FlatButton?, startPlus: FlatButton?, seenBtn: FlatButton?
    private var awayLogged = false, awayHidden = false
    private var startField: Field?
    private var footer: View!
    private var seen: SeenList?
    private var weekMini: WeekMini?
    private var rows: [RowUi] = []
    private var sugg: SuggestList?
    private weak var suggRow: RowUi?
    private var buttons: [FlatButton] = []
    private var snoozeMenu: NSMenu?

    final class RowUi {
        var name: Field
        var note: Field?
        var mins: Field?
        var minus: FlatButton?, plus: FlatButton?, remove: FlatButton?
        var brk: PillToggle?
        var breakManual = false     // you flipped the toggle yourself for the current name
        var minutes: Int
        var share: Double
        init(name: Field, minutes: Int, share: Double) { self.name = name; self.minutes = minutes; self.share = share }
        var views: [NSView] { return ([name, note, mins, minus, plus, remove, brk] as [NSView?]).compactMap { $0 } }
    }

    private var timeCols: Bool { return mode != .switchTo && mode != .clockIn }
    private var hasPeriod: Bool { return mode == .checkIn || mode == .clockOut || mode == .recover }
    private var hasStart: Bool { return mode == .clockIn || mode == .switchTo }

    init(_ app: App, _ mode: PopupMode, auto: Bool) {
        self.app = app; self.mode = mode; self.auto = auto
        snoozeMinutes = app.cfg.snoozeMin
        panel = PopupPanel(contentRect: CGRect(x: 0, y: 0, width: 580, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.popup = self
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.autorecalculatesKeyViewLoop = true
        panel.appearance = Theme.appearance
        canvas.paint = { [weak self] r in self?.paintFrame(r) }
        panel.contentView = canvas
        shownAt = Date(); lastNudge = shownAt
    }

    // MARK: build

    func build() {
        title = Label(titleText(), Theme.F(12.5, true), { Theme.text })
        sub = Label("", Theme.F(9.5), { Theme.muted })
        canvas.addSubview(title); canvas.addSubview(sub)
        brand = Wordmark(11)
        canvas.addSubview(brand)

        if mode == .weekDone {
            let wm = WeekMini(store: app.store, weekStart: weekStart)
            weekMini = wm
            canvas.addSubview(wm)
        } else {
            let s = SuggestList(frame: .zero)
            s.isHidden = true
            s.picked = { [weak self] c in self?.pick(c) }
            sugg = s

            if mode == .clockIn {
                addRowUi("", 0, nil, .nan, L.tr("What are you starting on?  (optional)"), withNote: false)
                buildStart(L.tr("Started at"), L.tr("type a time or use − / +"))
            } else if mode == .switchTo {
                addRowUi("", 0, nil, .nan, L.tr("Project you're switching to"), withNote: true)
                buildStart(L.tr("Since"), L.tr("if you switched a bit ago"))
            } else if mode == .edit, let e = editing {   // an idle stretch opens empty: type a project to turn it into work
                addRowUi(e.idle ? "" : e.project, e.minutes, e.note, .nan, e.idle ? L.tr("What were you working on?") : nil, withNote: true)
            } else if mode == .manual {
                addRowUi("", 60, nil, .nan, nil, withNote: true)
            } else { prefill() }

            if timeCols && mode != .edit {
                let b = FlatButton("+  " + L.tr("Add another project"), .ghost)
                b.font = Theme.F(9.5); b.fit(10); b.h = 30
                b.action = { [weak self] in self?.addAnotherRow() }
                addRow = b
                canvas.addSubview(b)
            }
            if hasPeriod, let sg = suggestion, sg.seen.isEmpty && sg.basis == "switch" {
                let text = sg.firstSwitch != nil ? "✦  " + L.f("Split at your switch ({0})", T.clock(sg.firstSwitch!)) : "✦  " + L.tr("From your switch")
                let l = Label(text, Theme.F(9), { Theme.muted })
                basisLbl = l
                canvas.addSubview(l)
            }
            if hasPeriod, let sg = suggestion, !sg.seen.isEmpty {
                let sl = SeenList(store: app.store, items: sg.seen, from: periodStart, to: periodEnd)
                sl.isHidden = true
                seen = sl
                canvas.addSubview(sl)
                let b = FlatButton("", .ghost)
                b.font = Theme.F(9); b.h = 30
                b.action = { [weak self] in
                    guard let me = self else { return }
                    me.seenShown = !me.seenShown
                    me.app.cfg.showSeen = me.seenShown
                    me.updateSeenButton(); me.relayout()
                }
                b.toolTip = L.tr("Which windows were in front during this stretch, and where they went")
                seenBtn = b
                canvas.addSubview(b)
                seenShown = app.cfg.showSeen
                updateSeenButton()
            }
            canvas.addSubview(s)   // on top of the rows
        }

        let f = View()
        f.backColor = { Theme.card }
        f.paint = { r in G.line(Theme.border, 0, 0.5, r.width, 0.5) }
        footer = f
        canvas.addSubview(f)
        status = Label("", Theme.F(9.25), { Theme.muted })
        f.addSubview(status)
        buildButtons()
        _ = updateAwayButton()
        updateSub()
        updateStatus()
        relayout()
    }

    /// Rows for a check-in: the activity/switch-based split, or the last project.
    private func prefill() {
        if let sg = suggestion, !sg.rows.isEmpty {
            let mins = Suggestion.distribute(sg.rows.map { $0.share }, defaultMinutes())
            for (i, r) in sg.rows.enumerated() { addRowUi(r.name, mins[i], r.note, r.share, nil, withNote: true) }
        } else {
            addRowUi(app.store.lastProject() ?? "", defaultMinutes(), nil, 1.0, nil, withNote: true)
        }
    }

    private func titleText() -> String {
        let now = Date()
        switch mode {
        case .checkIn: return L.tr("What have you been working on?")
        case .clockOut: return L.tr("Clocking out — log the last stretch?")
        case .clockIn: return auto ? Popup.greeting(now) + " " + L.tr("Ready to clock in?") : L.tr("Clock in")
        case .recover:
            if staleDay {
                let days = T.daysBetween(T.workDay(periodEnd), T.workDay(now))
                if days == 1 { return L.tr("You didn't clock out yesterday") }
                if days < 7 { return L.f("You didn't clock out on {0}", L.dowLong(periodEnd)) }
                return L.f("You didn't clock out on {0}", L.dayMonth(periodEnd))
            }
            return L.f("Welcome back — you were away {0}", L.long(Int(awayLen / 60)))
        case .manual: return L.tr("Add time") + " · " + L.dowDayMonth(day)
        case .edit: return L.tr("Edit entry") + " · " + L.dowDayMonth(day)
        case .switchTo: return L.tr("What are you switching to?")
        case .weekDone:
            return weekStart == T.weekStart(T.workDay(now)) ? L.tr("That's the week — report it?") : L.tr("Last week isn't reported yet")
        }
    }

    private static func greeting(_ now: Date) -> String {
        let h = T.hour(now)
        if h >= 4 && h < 12 { return L.tr("Good morning.") }
        if h >= 12 && h < 17 { return L.tr("Good afternoon.") }
        return L.tr("Good evening.")
    }

    private func buildButtons() {
        switch mode {
        case .checkIn:
            btn(L.f("Snooze {0}m", app.cfg.snoozeMin), .ghost, .snooze, L.p(app.cfg.snoozeMin, "Ask again in {0} minute", "Ask again in {0} minutes") + "  (esc)")
            let arrow = FlatButton("▾", .ghost)
            arrow.font = Theme.F(9)
            arrow.frame.size = CGSize(width: 24, height: 34)
            let menu = NSMenu()
            menu.appearance = Theme.appearance
            for m in [10, 20, 30, 60, 120] {
                let t = m < 60 ? L.p(m, "{0} minute", "{0} minutes") : L.p(m / 60, "{0} hour", "{0} hours")
                menu.addItem(Platform.menuItem(t) { [weak self] in self?.snoozeMinutes = m; self?.commit(.snooze) })
            }
            snoozeMenu = menu
            arrow.action = { [weak self, weak arrow] in
                guard let me = self, let a = arrow else { return }
                me.interacted = true
                _ = menu.popUp(positioning: nil, at: CGPoint(x: 0, y: a.h + 2), in: a)
            }
            arrow.toolTip = L.tr("Snooze for longer")
            buttons.append(arrow); footer.addSubview(arrow)
            btn(L.tr("Idle"), .secondary, .idle, L.tr("Nothing work-related this stretch — keep it empty (shown hollow, not counted)"))
            btn(L.tr("Log it"), .primary, .log, "↩")
        case .clockOut:
            btn(L.tr("Cancel"), .ghost, .cancel, L.tr("Stay clocked in") + "  (esc)")
            btn(L.tr("Just clock out"), .secondary, .clockOutOnly, L.tr("Clock out without logging this stretch"))
            btn(L.tr("Log & clock out"), .primary, .logAndClockOut, "↩")
        case .clockIn:
            btn(L.tr("Not today"), .ghost, .notToday, L.tr("Don't ask again until tomorrow"))
            btn(L.tr("Not now"), .secondary, .notNow, L.tr("Ask again in 2 hours") + "  (esc)")
            btn(L.tr("Clock in"), .primary, .clockIn, "↩")
        case .recover:
            btn(L.tr("Discard"), .secondary, .discard, L.tr("Don't log this stretch"))
            btn(L.tr("Log it"), .primary, .log, "↩")
        case .manual:
            btn(L.tr("Cancel"), .ghost, .cancel, "esc")
            btn(L.tr("Add"), .primary, .add, "↩")
        case .edit:
            btn(L.tr("Delete"), .danger, .delete, L.tr("Remove this entry"))
            btn(L.tr("Cancel"), .ghost, .cancel, "esc")
            btn(L.tr("Save"), .primary, .save, "↩")
        case .switchTo:
            if app.st.clockedIn { btn(L.tr("Log the hour now"), .ghost, .logNow, L.tr("Open a check-in instead")) }
            btn(L.tr("Cancel"), .ghost, .cancel, "esc")
            btn(L.tr("Switch"), .primary, .switchTo, "↩")
        case .weekDone:
            btn(L.tr("Later"), .ghost, .later, L.tr("Remind me next time I clock in") + "  (esc)")
            btn(L.tr("Report the week"), .primary, .report, L.tr("Opens the report and copies it") + "  (↩)")
        }
    }

    private func btn(_ text: String, _ kind: BtnKind, _ action: PopupAction, _ tip: String) {
        let b = FlatButton(text, kind).fit(kind == .primary ? 18 : 14)
        b.action = { [weak self] in self?.commit(action) }
        if !tip.isEmpty { b.toolTip = tip }
        buttons.append(b)
        footer.addSubview(b)
    }

    private func buildStart(_ label: String, _ hint: String) {
        let now = Date()
        let m = T.minuteOfDay(now)
        startAt = T.at(now, mode == .clockIn ? m / 5 * 5 : m)
        let l = Label(label, Theme.F(10), { Theme.muted })
        let minus = FlatButton("−"); minus.font = Theme.F(12)
        let plus = FlatButton("+"); plus.font = Theme.F(12)
        let field = Field(10.5, align: .center)
        field.value = T.clock(startAt)
        let hl = Label(hint, Theme.F(9), { Theme.faint })
        let step = mode == .switchTo ? 5 : 10
        minus.pressed = { [weak self] in self?.shiftStart(-step) }
        plus.pressed = { [weak self] in self?.shiftStart(step) }
        field.box.wheel = { [weak self] d in self?.shiftStart(d > 0 ? step : -step) }
        field.changed = { [weak self] in self?.clearError() }
        field.key = { [weak self] k in self?.handleKey(k) ?? false }
        startLbl = l; startMinus = minus; startPlus = plus; startField = field; startHint = hl
        for v in [l, minus, field, plus, hl] as [NSView] { canvas.addSubview(v) }
    }

    @discardableResult
    private func addRowUi(_ name: String, _ minutes: Int, _ note: String?, _ share: Double, _ cue: String?, withNote: Bool) -> RowUi {
        let nameField = Field(10.5)
        nameField.value = name
        nameField.cue = cue ?? L.tr("What did you work on?")
        let r = RowUi(name: nameField, minutes: minutes, share: share)
        if withNote {
            let nf = Field(9.5, subtle: true)
            nf.value = note ?? ""
            nf.cue = "✎  " + L.tr("Note (optional) — what exactly?")
            nf.h = noteH
            nf.changed = { [weak self] in self?.interacted = true }
            nf.key = { [weak self] k in self?.handleKey(k) ?? false }
            r.note = nf
            canvas.addSubview(nf)
            let pill = PillToggle(L.tr("Break"))
            pill.on = breakFor(name)
            pill.toggled = { [weak self, weak r] in self?.interacted = true; r?.breakManual = true; self?.updateStatus() }
            pill.toolTip = L.tr("Break / personal time — not counted as work and left out of the report.\nApplies to this project everywhere.")
            r.brk = pill
            canvas.addSubview(pill)
        }
        if timeCols {
            let mf = Field(10.5, align: .center)
            mf.value = T.hm(minutes)
            let minus = FlatButton("−"); minus.font = Theme.F(12)
            let plus = FlatButton("+"); plus.font = Theme.F(12)
            let remove = FlatButton("×", .ghost); remove.font = Theme.F(12)
            minus.toolTip = L.tr("−10 min (hold to repeat; ↓ in the time box, Shift for 5)")
            plus.toolTip = L.tr("+10 min (hold to repeat; ↑ in the time box, Shift for 5)")
            remove.toolTip = L.tr("Remove this row")
            mf.box.toolTip = L.tr("Type 45, 1:15, 1h 15m or 1.5 — or scroll / use ↑ ↓")
            mf.changed = { [weak self, weak r] in
                guard let me = self, let r = r else { return }
                me.clearError()
                me.minutesTouched = true
                if let v = T.parseDuration(r.mins?.value) { r.minutes = v }
                me.updateStatus()
            }
            mf.focusChanged = { [weak self, weak r] f in if !f, let r = r { self?.normalizeMins(r) } }
            mf.box.wheel = { [weak self, weak r] d in if let r = r { self?.step(r, d > 0 ? 10 : -10) } }
            mf.key = { [weak self] k in self?.handleKey(k) ?? false }
            minus.pressed = { [weak self, weak r] in if let r = r { self?.step(r, -10) } }
            plus.pressed = { [weak self, weak r] in if let r = r { self?.step(r, 10) } }
            remove.action = { [weak self, weak r] in if let r = r { self?.removeRow(r) } }
            r.mins = mf; r.minus = minus; r.plus = plus; r.remove = remove
            for v in [minus, mf, plus, remove] as [NSView] { canvas.addSubview(v) }
        }
        nameField.changed = { [weak self, weak r] in
            guard let me = self, let r = r else { return }
            me.clearError()
            me.nameChanged(r)
            if !me.suppressSugg { me.interacted = true; me.showSugg(r) }
        }
        nameField.focusChanged = { [weak self, weak r] f in
            guard let me = self, let r = r else { return }
            if f {
                if Store.clean(r.name.value).isEmpty { me.showSugg(r) } else if me.suggRow !== r { me.hideSugg() }
            } else {
                DispatchQueue.main.async { [weak me, weak r] in
                    guard let me = me, let r = r else { return }
                    if me.suggRow === r && !r.name.focused { me.hideSugg() }
                }
            }
        }
        nameField.key = { [weak self] k in self?.handleKey(k) ?? false }
        canvas.addSubview(nameField)
        rows.append(r)
        if let s = sugg, s.superview != nil { s.removeFromSuperview(); canvas.addSubview(s) }   // keep the list on top
        return r
    }

    private func nameChanged(_ r: RowUi) {
        if let b = r.brk { r.breakManual = false; b.on = breakFor(r.name.value); updateStatus() }
    }

    // MARK: layout & paint

    private func relayout() {
        guard title != nil, footer != nil else { return }
        var y: CGFloat = 22
        brand.at(W - pad - brand.w, y + 5)
        title.wrap(W - pad * 2 - brand.w - 16)
        title.at(pad - 1, y)
        y += title.h + 3
        fitSub()
        sub.at(pad, y)
        y += sub.h
        if let ab = awayBtn, !awayLogged {
            ab.at(pad - 9, y + 5)
            if let bb = awayBreakBtn { bb.at(ab.right + 4, y + 5) }
            y += ab.h + 5
        }
        y += 16

        if mode == .weekDone, let wm = weekMini {
            wm.frame = CGRect(x: pad, y: y, width: W - pad * 2, height: wm.preferredHeight)
            y += wm.h + 6
        } else {
            let multi = rows.count > 1 && timeCols
            let stepW: CGFloat = 36, minsW: CGFloat = 80, gap: CGFloat = 6, removeW: CGFloat = 30
            let nameW = timeCols ? (W - pad * 2) - (stepW * 2 + minsW + gap * 2 + 10) - (multi ? removeW + gap : 0) : W - pad * 2
            for r in rows {
                var x = pad
                r.name.frame = CGRect(x: x, y: y, width: nameW, height: rowH); x += nameW + 10
                if timeCols {
                    r.minus?.frame = CGRect(x: x, y: y, width: stepW, height: rowH); x += stepW + gap
                    r.mins?.frame = CGRect(x: x, y: y, width: minsW, height: rowH); x += minsW + gap
                    r.plus?.frame = CGRect(x: x, y: y, width: stepW, height: rowH); x += stepW + gap
                    r.remove?.isHidden = !multi
                    if multi { r.remove?.frame = CGRect(x: x, y: y + (rowH - 30) / 2, width: removeW, height: 30) }
                }
                y += rowH
                if suggShown && suggRow === r, let s = sugg {
                    y += 4
                    s.frame = CGRect(x: pad, y: y, width: nameW, height: s.preferredHeight)
                    y += s.h
                }
                if let note = r.note, let brk = r.brk {
                    y += 5
                    let pillW: CGFloat = 96
                    if timeCols {
                        note.frame = CGRect(x: pad, y: y, width: nameW, height: noteH)
                        brk.frame = CGRect(x: pad + nameW + 10, y: y + 2, width: pillW, height: noteH - 4)
                    } else {
                        note.frame = CGRect(x: pad, y: y, width: nameW - pillW - 10, height: noteH)
                        brk.frame = CGRect(x: pad + nameW - pillW, y: y + 2, width: pillW, height: noteH - 4)
                    }
                    y += noteH
                }
                y += 12
            }
            if hasStart, let l = startLbl, let mi = startMinus, let f = startField, let pl = startPlus, let hl = startHint {
                y += 2
                l.at(pad, y + (rowH - l.h) / 2)
                var x = pad + max(l.w, 70) + 14
                mi.frame = CGRect(x: x, y: y, width: 36, height: rowH); x += 36 + 6
                f.frame = CGRect(x: x, y: y, width: 88, height: rowH); x += 88 + 6
                pl.frame = CGRect(x: x, y: y, width: 36, height: rowH); x += 36 + 14
                hl.wrap(W - pad - x)
                hl.at(x, y + (rowH - hl.h) / 2)
                y += rowH + 4
            }
            var line = false
            if let a = addRow {
                let showAdd = rows.count < 8
                a.isHidden = !showAdd
                if showAdd { a.at(pad - 10, y - 4); line = true }
            }
            if let sb = seenBtn { sb.at(W - pad - sb.w + 10, y - 4); line = true }
            if let bl = basisLbl { bl.at(W - pad - bl.w, y - 4 + (30 - bl.h) / 2); line = true }
            if line { y += 28 }
            if let sl = seen {
                sl.isHidden = !seenShown
                if seenShown {
                    y += 4
                    sl.frame = CGRect(x: pad, y: y, width: W - pad * 2, height: sl.preferredHeight)
                    y += sl.h + 4
                }
            }
        }
        y += 12

        // footer
        let fh: CGFloat = 34 + 28
        footer.frame = CGRect(x: 1, y: y, width: W - 2, height: fh)
        let by: CGFloat = 14
        var bx = footer.w - pad + 1
        for i in stride(from: buttons.count - 1, through: 0, by: -1) {
            let b = buttons[i]
            if mode == .edit && i == 0 { continue }
            b.at(bx - b.w, by)
            let tight = b.title == "▾" || (i + 1 < buttons.count && buttons[i + 1].title == "▾")
            bx -= b.w + (tight ? 0 : 8)
        }
        if mode == .edit { buttons[0].at(pad - 4, by) }
        status.isHidden = !(mode != .edit || errorShown)
        let statusX = mode == .edit ? buttons[0].right + 10 : pad - 1
        statusMaxW = max(40, bx - statusX - 4)
        status.wrap(statusMaxW)
        status.at(statusX, by + (34 - status.h) / 2)
        resize(height: y + fh + 1)
        canvas.repaintAll()
    }

    /// Changes the height while keeping the top edge where it is (the panel hangs from the top of the screen).
    private func resize(height: CGFloat) {
        let f = panel.frame
        if abs(f.height - height) < 0.5 && abs(f.width - W) < 0.5 { return }
        let top = f.maxY
        panel.setFrame(CGRect(x: f.minX, y: top - height, width: W, height: height), display: true)
    }

    private func paintFrame(_ r: CGRect) {
        G.fillRect(Theme.bg, r)
        let hot = pulse % 2 == 1
        G.fillRect(hot ? Theme.fillHi : Theme.fill, CGRect(x: 0, y: 0, width: r.width, height: 3))
        G.strokeRound(hot ? Theme.ink : Theme.border, r.insetBy(dx: 0.5, dy: 0.5), 0)
    }

    private func updateSeenButton() {
        guard let sb = seenBtn, let sg = suggestion else { return }
        let basis: String
        if sg.basis == "switch", let fs = sg.firstSwitch { basis = L.f("Split at your switch ({0})", T.clock(fs)) }
        else if sg.basis == "switch" { basis = L.tr("From your switch") }
        else if sg.basis == "activity" { basis = L.tr("Split from your activity") }
        else { basis = L.tr("What I saw") }
        sb.title = "✦  " + basis + (seenShown ? "  ▴" : "  ▾")
        sb.fit(9)
    }

    // MARK: show / close

    func show(activate: Bool) {
        if title == nil { build() }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let vf = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let h = panel.frame.height
        panel.setFrame(CGRect(x: vf.midX - W / 2, y: vf.maxY - 16 - h, width: W, height: h), display: true)
        if activate { panel.makeKeyAndOrderFront(nil); focusFirst() } else { panel.orderFrontRegardless() }
        shownAt = Date()
    }

    func focusIn() {
        interacted = true
        panel.makeKeyAndOrderFront(nil)
        focusFirst()
    }

    private func focusFirst() {
        if mode == .weekDone { return }
        let r = rows.first { Store.clean($0.name.value).isEmpty } ?? rows.first
        r?.name.focus()
    }

    func close() {
        if closing { return }
        closing = true
        isClosed = true
        pulseTimer?.invalidate()
        panel.orderOut(nil)
        panel.close()
    }

    func pulseIt() {
        pulse = 6
        pulseTimer?.invalidate()
        pulseTimer = Timer.scheduledTimer(withTimeInterval: 0.17, repeats: true) { [weak self] t in
            guard let me = self else { t.invalidate(); return }
            me.pulse -= 1
            me.canvas.needsDisplay = true
            if me.pulse <= 0 { t.invalidate() }
        }
        canvas.needsDisplay = true
    }

    func themeChanged() { panel.appearance = Theme.appearance; canvas.repaintAll() }

    // MARK: live updates

    private var rawMinutes: Int { return max(0, Int(T.minutes(periodStart, periodEnd).rounded())) }

    private func elapsed() -> Int {
        var m = T.minutes(periodStart, periodEnd)
        if awayExcluded { m -= Double(awayMin) }
        return max(0, T.round5(m))
    }

    private func defaultMinutes() -> Int { return max(5, elapsed()) }

    /// Re-spreads the suggested split over the (growing) stretch, until you touch the times.
    private func rescale() {
        if minutesTouched || rows.isEmpty || !timeCols || rows.contains(where: { $0.share.isNaN }) { return }
        let mins = Suggestion.distribute(rows.map { $0.share }, defaultMinutes())
        for (i, r) in rows.enumerated() {
            if r.mins?.focused == true || r.minutes == mins[i] { continue }
            r.minutes = mins[i]
            r.mins?.value = T.hm(mins[i])
        }
    }

    /// Called by the app every tick while the popup is open.
    func live(_ now: Date, awayMin newAway: Int) {
        if closing { return }
        if mode != .checkIn && mode != .clockOut { return }
        periodEnd = now
        let awayChanged = newAway != awayMin
        awayMin = newAway
        rescale()
        let h = sub.h
        updateSub()
        let btnChanged = updateAwayButton()
        updateStatus()
        if sub.h != h || btnChanged || awayChanged { relayout() }
    }

    private func updateAwayButton() -> Bool {
        let want = mode == .checkIn && awayMin >= 10 && !awayLogged
        if want && awayBtn == nil {
            let a = FlatButton("", .ghost)
            a.font = Theme.F(9); a.h = 26
            a.action = { [weak self] in self?.toggleAway() }
            awayBtn = a
            canvas.addSubview(a)
            let b = FlatButton("+  " + L.tr("Log it as a break"), .ghost)
            b.font = Theme.F(9); b.fit(9); b.h = 26
            b.action = { [weak self] in self?.awayAsBreak() }
            b.toolTip = L.tr("Adds a break row for the time you were away")
            awayBreakBtn = b
            canvas.addSubview(b)
        }
        guard let ab = awayBtn else { return false }
        if awayLogged {
            if awayHidden { return false }
            awayHidden = true
            ab.isHidden = true; awayBreakBtn?.isHidden = true
            return true
        }
        let text = awayExcluded ? "↺  " + L.tr("Count the away time again") : "−  " + L.f("Don't count the ~{0} away", L.long(awayMin))
        if ab.title == text { return false }
        ab.title = text
        ab.fit(9)
        return true
    }

    /// Turns the time away from the Mac into a break row; the other rows shrink to make room.
    private func awayAsBreak() {
        interacted = true; minutesTouched = true
        awayExcluded = false
        for x in rows { normalizeMins(x) }
        let brk = max(5, T.round5(Double(awayMin)))
        let rest = max(5, defaultMinutes() - brk)
        let mins = Suggestion.distribute(rows.map { Double(max(1, $0.minutes)) }, rest)
        for (i, r) in rows.enumerated() { r.minutes = mins[i]; r.mins?.value = T.hm(mins[i]) }
        let last = app.store.data.projects.filter { $0.isBreak }.max { ($0.lastUsed ?? "") < ($1.lastUsed ?? "") }
        let r = addRowUi(last?.name ?? L.tr("Break"), brk, nil, .nan, nil, withNote: true)
        r.brk?.on = true; r.breakManual = true
        awayLogged = true
        _ = updateAwayButton()
        hideSugg()
        updateSub(); updateStatus(); relayout()
        r.name.focus()
    }

    private func breakFor(_ name: String) -> Bool {
        if let p = app.store.findProject(name) { return p.isBreak }
        return Store.looksLikeBreak(name)
    }

    private func toggleAway() {
        awayExcluded = !awayExcluded
        interacted = true
        let touched = minutesTouched
        minutesTouched = false
        if rows.count == 1 && rows[0].share.isNaN { rows[0].share = 1 }
        rescale()
        minutesTouched = touched
        _ = updateAwayButton()
        updateSub(); updateStatus(); relayout()
    }

    private func spanText(_ a: Date, _ b: Date) -> String {
        let sameDay = T.workDay(a) == T.workDay(b) && T.workDay(b) == T.workDay(Date())
        let fa = sameDay ? T.clock(a) : L.dow(a) + " " + T.clock(a)
        let fb = (sameDay || T.workDay(a) == T.workDay(b)) ? T.clock(b) : L.dow(b) + " " + T.clock(b)
        return fa + " → " + fb
    }

    private func updateSub() {
        var s = ""
        let st = app.st
        switch mode {
        case .checkIn:
            s = L.f("Last {0}", T.hm(rawMinutes)) + "  ·  " + spanText(periodStart, periodEnd)
            if awayMin >= 5 { s += "  ·  " + L.f("away from the Mac ~{0}", L.long(awayMin)) }
        case .clockOut:
            s = L.f("Since your last check-in: {0}", T.hm(rawMinutes)) + "  ·  " + spanText(periodStart, periodEnd)
        case .clockIn:
            let every = app.cfg.intervalMin == 60 ? L.tr("You'll get a check-in every hour.") : L.f("You'll get a check-in every {0} min.", app.cfg.intervalMin)
            s = every + " " + L.tr("When did you start?")
        case .recover:
            let span = "\(spanText(periodStart, periodEnd))  (\(T.hm(rawMinutes)))"
            s = staleDay ? L.f("Unlogged after your last check-in: {0}", span) : L.f("Unlogged before you stepped away: {0}", span)
        case .manual:
            s = L.tr("Goes straight into that day — no time range needed.")
        case .edit:
            if let e = editing {
                s = e.idle ? L.f("Idle {0}–{1} — type a project to count it as work", e.start ?? "", e.end ?? "")
                    : e.start != nil ? L.f("Logged {0}–{1}", e.start!, e.end ?? "") : L.tr("Added manually")
            }
        case .switchTo:
            if !st.clockedIn { s = L.tr("You're clocked out — switching clocks you in from that time.") }
            else {
                if let cur = st.current, !cur.isEmpty {
                    if let since = T.parse(st.currentSince) { s = L.f("On {0} since {1}.", cur, T.clock(since)) + " " }
                    else { s = L.f("Last logged: {0}.", cur) + " " }
                }
                s += L.tr("Your next check-in gets split at this point.")
            }
        case .weekDone:
            let es = app.store.work(app.store.entriesInWeek(weekStart))
            let days = Set(es.map { $0.date }).count
            s = L.weekRange(weekStart) + "  ·  " + L.p(days, "{1} logged across {0} day", "{1} logged across {0} days", T.hm(es.reduce(0) { $0 + $1.minutes }))
        }
        if sub.text != s { sub.text = s; fitSub() }
    }

    /// The subtitle wraps onto a second line when it needs to (long project names, longer languages).
    private func fitSub() {
        sub.wrap(W - pad * 2)
        if sub.text.isEmpty { sub.h = G.measure("x", sub.font).height }
    }

    private func updateStatus() {
        if errorShown { return }
        switch mode {
        case .clockIn:
            setStatus(app.hotkeyOk ? L.tr("Tip: Ctrl+Alt+H — switch project or log time from anywhere") : "", { Theme.faint }); return
        case .switchTo:
            setStatus(app.hotkeyOk ? L.tr("Ctrl+Alt+H opens this from anywhere") : "", { Theme.faint }); return
        case .weekDone:
            setStatus(L.tr("Copies it to the clipboard and saves a .txt"), { Theme.faint }); return
        case .edit:
            return
        default: break
        }
        let total = rows.reduce(0) { $0 + (T.parseDuration($1.mins?.value) ?? $1.minutes) }
        if mode == .manual { setStatus(L.f("Total {0}", T.hm(total)), { Theme.muted }); return }
        let brkMin = rows.filter { $0.brk?.on == true }.reduce(0) { $0 + (T.parseDuration($1.mins?.value) ?? $1.minutes) }
        let brkText = brkMin > 0 ? "  ·  " + L.f("incl. {0} break", T.hm(brkMin)) : ""
        let el = elapsed(), diff = el - total
        if abs(diff) < 5 { setStatus("●  " + L.f("{0} logged", T.hm(total)) + brkText, { Theme.green }) }
        else if diff > 0 { setStatus(L.f("{0} of {1}", T.hm(total), T.hm(el)) + "  ·  " + L.f("{0} unlogged", T.hm(diff)), { Theme.amber }) }
        else { setStatus(T.hm(total) + "  ·  " + L.f("{0} more than the {1} stretch", T.hm(-diff), T.hm(el)), { Theme.amber }) }
    }

    private var statusMaxW: CGFloat = 300

    private func setStatus(_ text: String, _ c: @escaping () -> NSColor) {
        status.text = text
        status.color = c
        status.wrap(statusMaxW)
        status.y = 14 + (34 - status.h) / 2
        status.needsDisplay = true
    }


    private func setError(_ text: String) {
        errorShown = true
        status.isHidden = false
        setStatus(text, { Theme.red })
        relayout()
    }

    private func clearError() {
        if !errorShown { return }
        errorShown = false
        updateStatus()
        relayout()
    }

    // MARK: rows

    private func step(_ r: RowUi, _ d: Int) {
        interacted = true; minutesTouched = true
        let cur = T.parseDuration(r.mins?.value) ?? r.minutes
        let st = abs(d)
        var next: Int
        if cur % st != 0 { next = d > 0 ? (cur / st + 1) * st : (cur / st) * st } else { next = cur + d }
        next = max(0, min(24 * 60, next))
        r.minutes = next
        r.mins?.value = T.hm(next)
        if r.mins?.focused == true { r.mins?.selectAll() }
        updateStatus()
    }

    private func normalizeMins(_ r: RowUi) {
        guard let m = r.mins else { return }
        if let v = T.parseDuration(m.value) {
            r.minutes = v
            if m.value != T.hm(v) { m.value = T.hm(v) }
        } else { m.value = T.hm(r.minutes); m.error = true }
        updateStatus()
    }

    private func addAnotherRow() {
        if rows.count >= 8 { return }
        interacted = true; minutesTouched = true
        for x in rows { normalizeMins(x) }
        let remaining = hasPeriod ? elapsed() - rows.reduce(0) { $0 + $1.minutes } : 0
        var give: Int
        if !hasPeriod { give = 30 }
        else if remaining >= 5 { give = remaining }
        else {
            // Split the biggest row in half so the total stays the same.
            let big = rows.max { $0.minutes < $1.minutes }!
            give = big.minutes >= 20 ? (big.minutes / 2) / 5 * 5 : 0
            if give > 0 { big.minutes -= give; big.mins?.value = T.hm(big.minutes) }
        }
        let r = addRowUi("", give, nil, .nan, nil, withNote: true)
        hideSugg()
        relayout()
        updateStatus()
        r.name.focus()
    }

    private func removeRow(_ r: RowUi) {
        if rows.count <= 1 { return }
        interacted = true; minutesTouched = true
        if suggRow === r { hideSugg() }
        rows.removeAll { $0 === r }
        for v in r.views { v.removeFromSuperview() }
        relayout()
        updateStatus()
    }

    // MARK: suggestions (autocomplete)

    private func showSugg(_ r: RowUi) {
        guard let s = sugg, !suppressSugg else { return }
        let q = Store.clean(r.name.value)
        let exclude = Set(rows.filter { $0 !== r }.map { Store.clean($0.name.value).lowercased() }.filter { !$0.isEmpty })
        let list = app.store.suggest(q, exclude: exclude, max: 5)
        let now = Date()
        var items: [Choice] = list.map { p in
            Choice(name: p.name, detail: (p.isBreak ? L.tr("break") + "  ·  " : "") + L.ago(T.parse(p.lastUsed), now),
                   color: p.isBreak ? Theme.breakColor : Theme.projectColor(p.color))
        }
        let exact = list.contains { $0.name.lowercased() == q.lowercased() }
        if !q.isEmpty && !exact {
            items.append(Choice(name: list.isEmpty ? L.tr("New project — it'll be remembered for next time") : L.f("Esc keeps “{0}” as a new project", q),
                                detail: nil, color: Theme.faint, isHint: true))
        }
        if items.isEmpty { hideSugg(); return }
        s.query = q
        s.items = items
        // Recent list (empty box): nothing preselected, so Enter never picks a project you didn't choose.
        s.sel = q.isEmpty ? -1 : (items.firstIndex { !$0.isHint } ?? -1)
        let wasVisible = suggShown && suggRow === r
        suggRow = r
        s.isHidden = false; suggShown = true
        if !wasVisible || s.h != s.preferredHeight { relayout() }
        s.needsDisplay = true
    }

    private func hideSugg() {
        guard let s = sugg, suggShown else { suggRow = nil; return }
        s.isHidden = true; suggShown = false
        suggRow = nil
        relayout()
    }

    private func pick(_ c: Choice) {
        guard let r = suggRow else { return }
        interacted = true
        suppressSugg = true
        r.name.value = c.name
        nameChanged(r)
        suppressSugg = false
        hideSugg()
        r.name.focus()
        DispatchQueue.main.async { [weak r] in
            if let ed = r?.name.box.currentEditor() as? NSTextView { ed.setSelectedRange(NSRange(location: (c.name as NSString).length, length: 0)) }
        }
    }

    private func focusedRow() -> (RowUi?, inName: Bool, inMins: Bool, inNote: Bool) {
        for r in rows {
            if r.name.focused { return (r, true, false, false) }
            if r.mins?.focused == true { return (r, false, true, false) }
            if r.note?.focused == true { return (r, false, false, true) }
        }
        return (nil, false, false, false)
    }

    // MARK: keys & commit

    /// Keys from the fields and the panel. Returns true when used.
    @discardableResult
    func handleKey(_ k: String) -> Bool {
        interacted = true
        let (row, inName, inMins, _) = focusedRow()
        let suggOpen = sugg != nil && suggShown
        let inStart = startField?.focused == true
        switch k {
        case "esc":
            if suggOpen { hideSugg(); return true }
            escapeAction()
            return true
        case "enter":
            if suggOpen, let cur = sugg?.current, let r = row, inName {
                // Typed text already equals the suggestion → just submit.
                if Store.clean(r.name.value).lowercased() == cur.name.lowercased() { pick(cur); commit(primaryAction); return true }
                pick(cur)
                return true
            }
            commit(primaryAction)
            return true
        case "tab":
            if suggOpen, let cur = sugg?.current, let r = row, inName {
                pick(cur)
                if let n = r.note { n.focus() } else if let m = r.mins { m.focus() } else { startField?.focus() }
                return true
            }
            return false
        case "down":
            if suggOpen { sugg?.moveSel(1); return true }
            if inMins, let r = row { step(r, -10); return true }
            if inName, let r = row { showSugg(r); return true }
            if inStart { shiftStart(-(mode == .switchTo ? 5 : 10)); return true }
            return false
        case "up":
            if suggOpen { sugg?.moveSel(-1); return true }
            if inMins, let r = row { step(r, 10); return true }
            if inStart { shiftStart(mode == .switchTo ? 5 : 10); return true }
            return false
        case "shift-down":
            if inMins, let r = row { step(r, -5); return true }
            if inStart { shiftStart(-1); return true }
            return false
        case "shift-up":
            if inMins, let r = row { step(r, 5); return true }
            if inStart { shiftStart(1); return true }
            return false
        default:
            return false
        }
    }

    private var primaryAction: PopupAction {
        switch mode {
        case .clockOut: return .logAndClockOut
        case .clockIn: return .clockIn
        case .manual: return .add
        case .edit: return .save
        case .switchTo: return .switchTo
        case .weekDone: return .report
        default: return .log
        }
    }

    private func escapeAction() {
        switch mode {
        case .checkIn: snoozeMinutes = app.cfg.snoozeMin; commit(.snooze)
        case .clockIn: commit(.notNow)
        case .weekDone: commit(.later)
        case .recover: break   // needs an explicit choice
        default: commit(.cancel)
        }
    }

    private func shiftStart(_ d: Int) {
        guard let f = startField else { return }
        interacted = true
        let now = Date()
        var t = resolveStart(now) ?? startAt
        let st = abs(d)
        let mins = T.minuteOfDay(t)
        let next = mins % st != 0 ? (d > 0 ? (mins / st + 1) * st : mins / st * st) : mins + d
        t = T.addMinutes(T.startOfDay(t), Double(next))
        if t > now { t = T.at(now, T.minuteOfDay(now)) }
        startAt = t
        f.value = T.clock(t)
        if f.focused { f.selectAll() }
    }

    private func resolveStart(_ now: Date) -> Date? {
        guard let f = startField, var t = T.parseClock(f.value, T.startOfDay(now)) else { return nil }
        if t > T.addMinutes(now, 1) {
            if T.minutes(now, t) / 60 > 12 { t = T.addDays(t, -1) }   // e.g. 23:30 typed just after midnight
            else { return nil }
        }
        return t
    }

    func commit(_ a: PopupAction) {
        if closing { return }
        interacted = true
        var result: [Row]?
        if a == .log || a == .logAndClockOut || a == .add || a == .save {
            guard let r = collect() else { return }
            result = r
        }
        if a == .clockIn || a == .switchTo {
            guard let t = resolveStart(Date()) else {
                startField?.error = true
                setError(L.tr("Use a time like 9:30 — and not in the future"))
                return
            }
            let name = Store.clean(rows[0].name.value)
            if a == .switchTo && name.isEmpty {
                rows[0].name.error = true
                setError(L.tr("Type the project you're switching to"))
                rows[0].name.focus()
                return
            }
            startAt = t
            startProject = name.isEmpty ? nil : name
            let note = rows[0].note.map { Store.clean($0.value) }
            startNote = (note ?? "").isEmpty ? nil : note
            startBreak = rows[0].brk?.on
        }
        app.onPopup(self, a, result)
    }

    private func collect() -> [Row]? {
        for r in rows { normalizeMins(r) }
        var res: [Row] = []
        var err: String?
        var errField: Field?
        for r in rows {
            let name = Store.clean(r.name.value)
            let note = r.note.map { Store.clean($0.value) } ?? ""
            if name.isEmpty && r.minutes == 0 && rows.count > 1 { continue }
            if name.isEmpty {
                r.name.error = true
                if err == nil { err = L.tr("Type what you worked on"); errField = r.name }
                continue
            }
            if r.minutes <= 0 {
                r.mins?.error = true
                if err == nil { err = L.f("Set a time for {0}", name); errField = r.mins }
                continue
            }
            res.append(Row(name, r.minutes, note: note.isEmpty ? nil : note, isBreak: r.brk?.on))
        }
        if err == nil && res.isEmpty { err = L.tr("Type what you worked on"); errField = rows[0].name; errField?.error = true }
        if let e = err {
            setError(e)
            errField?.error = true
            errField?.focus()
            return nil
        }
        return res
    }
}

/// "What I saw": windows in front during the stretch and the project each went to.
final class SeenList: View {
    let store: Store
    let items: [Evidence]
    let from: Date, to: Date
    private let maxLines = 7
    private let lineH: CGFloat = 24, headH: CGFloat = 26

    init(store: Store, items: [Evidence], from: Date, to: Date) {
        self.store = store; self.items = items; self.from = from; self.to = to
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private var lines: Int { return min(maxLines, items.count) + (items.count > maxLines ? 1 : 0) }
    var preferredHeight: CGFloat { return headH + CGFloat(lines) * lineH + 10 }

    override func draw(_ dirtyRect: NSRect) {
        let box = bounds.insetBy(dx: 0.5, dy: 0.5)
        G.fillRound(Theme.card, box, Theme.radius + 2)
        G.strokeRound(Theme.border, box, Theme.radius + 2)
        let tracked = Int((items.reduce(0) { $0 + $1.seconds } / 60).rounded())
        let head = "\(L.tr("What I saw").uppercased(with: L.locale))  ·  \(T.clock(from)) → \(T.clock(to))  ·  \(L.f("{0} of active windows", T.hm(tracked)))"
        G.text(head, Theme.F(8, true), Theme.faint, CGRect(x: 12, y: 4, width: w - 24, height: headH - 4))
        var y = headH
        let durW: CGFloat = 40, appW: CGFloat = 104, projW: CGFloat = 150
        for it in items.prefix(maxLines) {
            let r = CGRect(x: 12, y: y, width: w - 24, height: lineH)
            G.text(T.hm(Int((it.seconds / 60).rounded())), Theme.F(9, true), Theme.muted, CGRect(x: r.minX, y: r.minY, width: durW, height: r.height))
            G.text(ActivityTracker.shortApp(it.app), Theme.F(9), Theme.faint, CGRect(x: r.minX + durW, y: r.minY, width: appW - 8, height: r.height))
            G.text(it.title, Theme.F(9), Theme.text, CGRect(x: r.minX + durW + appW, y: r.minY, width: r.width - durW - appW - projW - 8, height: r.height))
            let pr = CGRect(x: r.maxX - projW, y: r.minY, width: projW, height: r.height)
            if let p = it.project {
                let weak = it.source == "context" || it.source == "last"
                let col = Theme.projectColor(store.colorOf(p))
                G.dot(weak ? Theme.mix(Theme.card, col, 0.55) : col, pr.minX + 5, pr.midY, 3.5)
                G.text((weak ? "≈ " : "") + p, Theme.F(9), weak ? Theme.muted : Theme.text, CGRect(x: pr.minX + 14, y: pr.minY, width: pr.width - 14, height: pr.height))
            } else {
                G.text(L.tr("not sure"), Theme.F(9), Theme.faint, CGRect(x: pr.minX + 14, y: pr.minY, width: pr.width - 14, height: pr.height))
            }
            y += lineH
        }
        if items.count > maxLines {
            let rest = Array(items.dropFirst(maxLines))
            let text = L.p(rest.count, "+{0} more window", "+{0} more windows") + "  ·  " + T.hm(Int((rest.reduce(0) { $0 + $1.seconds } / 60).rounded()))
            G.text(text, Theme.F(9), Theme.faint, CGRect(x: 12 + durW, y: y, width: w - 24, height: lineH))
        }
    }
}

/// Compact per-project totals for the week reminder.
final class WeekMini: View {
    let store: Store
    let weekStart: Date
    private let rowH: CGFloat = 26

    init(store: Store, weekStart: Date) {
        self.store = store; self.weekStart = weekStart
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private var totals: [(name: String, minutes: Int)] { return store.totals(store.work(store.entriesInWeek(weekStart))) }
    var preferredHeight: CGFloat { let n = totals.count; return CGFloat(max(1, min(5, n) + (n > 5 ? 1 : 0))) * rowH }

    override func draw(_ dirtyRect: NSRect) {
        let tot = totals
        let sum = max(1, tot.reduce(0) { $0 + $1.minutes })
        var y: CGFloat = 0
        let barX: CGFloat = 200, barW = w - 200 - 70
        for kv in tot.prefix(5) {
            let col = Theme.projectColor(store.colorOf(kv.name))
            G.dot(col, 5, y + rowH / 2, 4)
            G.text(kv.name, Theme.F(10), Theme.text, CGRect(x: 16, y: y, width: barX - 24, height: rowH))
            G.fillRound(Theme.selected(Theme.bg), CGRect(x: barX, y: y + rowH / 2 - 3, width: barW, height: Theme.radius), 3)
            G.fillRound(col, CGRect(x: barX, y: y + rowH / 2 - 3, width: max(4, barW * CGFloat(kv.minutes) / CGFloat(sum)), height: Theme.radius), 3)
            G.text(T.hm(kv.minutes), Theme.F(10, true), Theme.text, CGRect(x: w - 62, y: y, width: 60, height: rowH), align: .right)
            y += rowH
        }
        if tot.count > 5 {
            let text = L.p(tot.count - 5, "+{0} more", "+{0} more") + "  ·  " + T.hm(tot.dropFirst(5).reduce(0) { $0 + $1.minutes })
            G.text(text, Theme.F(9.25), Theme.muted, CGRect(x: 16, y: y, width: w - 16, height: rowH))
        }
    }
}
