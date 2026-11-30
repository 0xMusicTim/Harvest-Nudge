#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// First launch: what the app does, plus the few choices worth making up front.
final class WelcomeWindow: ThemedWindow {
    private let app: App
    private var nInterval: Stepper!
    private var cStartup: FlatCheck!, cTrack: FlatCheck!
    private var tiles: [ThemeTile] = []
    private var done = false
    private let finished: (() -> Void)?

    init(_ app: App, _ finished: (() -> Void)?) {
        self.app = app
        self.finished = finished
        super.init(title: L.tr("Welcome") + " — Harvest Nudge", size: CGSize(width: 620, height: 600))
        build()
    }

    private func build() {
        let c = app.cfg
        let W: CGFloat = 620, pad: CGFloat = 30, cw = W - pad * 2
        func add(_ v: NSView) { canvas.addSubview(v) }

        let mark = Wordmark(16)
        mark.at(pad, 28)
        add(mark)
        // languages, each in its own words, so anyone can find theirs before reading anything else
        var lx = W - pad + 10
        for code in L.codes.reversed() {
            let cur = code == L.code
            let b = FlatButton(L.nativeName(code), cur ? .secondary : .ghost)
            b.font = Theme.F(9, cur)
            b.fit(8); b.h = 28
            lx -= b.w
            b.at(lx, 22)
            lx -= 2
            if !cur { b.action = { [weak self] in self?.switchLanguage(code) } }
            add(b)
        }
        let ttl = Label(L.tr("Welcome to Harvest Nudge"), Theme.F(16, true), { Theme.text })
        ttl.at(pad - 2, 70)
        add(ttl)
        var y = ttl.bottom + 10
        y = para(L.tr("Every hour a small window pops up at the top of the screen and asks what you've been working on. Answer in a few seconds — and on Friday your week is ready to copy into Harvest."),
                 pad, y, cw, { Theme.muted }, 10.5) + 22

        y = head(L.tr("Look"), pad, y)
        var tx = pad
        for n in Theme.names {
            let t = ThemeTile(n)
            t.at(tx, y)
            t.picked = { [weak self] name in
                guard let me = self else { return }
                me.app.setTheme(name)
                for k in me.tiles { k.needsDisplay = true }
            }
            tiles.append(t); add(t)
            tx += t.w + 10
        }
        y += tiles[0].h + 24

        y = head(L.tr("Settings"), pad, y)
        let lbl = Label(L.tr("Check in every"), Theme.F(10), { Theme.text })
        if lbl.w > 140 { lbl.wrap(140) }
        lbl.at(pad, y + (34 - lbl.h) / 2)
        add(lbl)
        nInterval = Stepper(c.intervalMin, 5, 480, 5)
        nInterval.at(pad + 150, y)
        add(nInterval)
        let unit = Label(L.tr("min"), Theme.F(9.5), { Theme.muted })
        unit.at(nInterval.right + 10, y + (34 - unit.h) / 2)
        add(unit)
        y += 46
        cStartup = FlatCheck(L.tr("Open Harvest Nudge when I log in"), c.startWithWindows)
        cStartup.limit(cw)
        cStartup.at(pad, y)
        add(cStartup)
        y += 34
        cTrack = FlatCheck(L.tr("Suggest projects from the apps I use"), c.trackActivity)
        cTrack.limit(cw)
        cTrack.at(pad, y)
        add(cTrack)
        y += 30
        y = para(L.tr("While you're clocked in it notes which app is in front (and, if you allow it, the window title), so check-ins can pre-fill your projects. It stays in a folder on this Mac — nothing is sent anywhere. You can turn it off in Settings."),
                 pad + 28, y, cw - 28, { Theme.faint }, 9) + 26

        let sep = y
        canvas.paint = { _ in G.line(Theme.border, pad, sep + 0.5, W - pad, sep + 0.5) }
        y += 18
        let go = FlatButton(L.tr("Get started"), .primary).fit(26)
        let tipText = app.hotkeyOk ? L.tr("Tip: Ctrl+Alt+H switches project or logs time from anywhere.") : L.tr("Find it in the menu bar, at the top of the screen.")
        let tip = Label(tipText, Theme.F(9), { Theme.faint })
        tip.wrap(cw - go.w - 16)
        go.at(W - pad - go.w, y)
        tip.at(pad, y + (go.h - tip.h) / 2)
        add(tip); add(go)
        go.action = { [weak self] in self?.close() }
        keyHandler = { [weak self] k in
            if k == "enter" || k == "esc" { self?.close(); return true }
            return false
        }
        setContentSize(W, go.bottom + 24)
    }

    private func head(_ t: String, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
        let h = Label(t.uppercased(with: L.locale), Theme.F(8.5, true), { Theme.ink })
        h.at(x, y)
        canvas.addSubview(h)
        return y + 28
    }

    private func para(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ c: @escaping () -> NSColor, _ pt: Double) -> CGFloat {
        let l = Label(t, Theme.F(pt), c)
        l.wrap(w)
        l.frame = CGRect(x: x, y: y, width: w, height: l.h + 4)
        canvas.addSubview(l)
        return l.bottom
    }

    /// "Get started", Enter, Esc or closing the window: keep what's chosen and carry on.
    private func finish() {
        if done { return }
        done = true
        let c = app.cfg
        let old = c.intervalMin
        c.intervalMin = nInterval.value
        c.startWithWindows = cStartup.on
        c.trackActivity = cTrack.on
        c.theme = Theme.current.name
        app.applySettings(oldInterval: old)
        if let f = finished { DispatchQueue.main.async(execute: f) }
    }

    /// Rebuilds this window in another language, keeping what's been chosen so far.
    private func switchLanguage(_ code: String) {
        let c = app.cfg
        c.intervalMin = nInterval.value; c.startWithWindows = cStartup.on; c.trackActivity = cTrack.on
        c.language = code
        app.setLanguage(code)
        let next = WelcomeWindow(app, finished)
        app.replaceWelcome(next)
        let topLeft = CGPoint(x: frame.minX, y: frame.maxY)
        next.setFrameTopLeftPoint(topLeft)
        next.makeKeyAndOrderFront(nil)
        done = true            // closing this one isn't "Get started"
        onClose = nil
        close()
    }

    override func close() {
        finish()
        super.close()
    }
}
