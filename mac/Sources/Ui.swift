#if canImport(AppKit)
import AppKit
#endif
import Foundation

// MARK: - theme

enum Theme {
    static let radius: CGFloat = 4       // brand is geometric and flat: small corners
    /// Layout is in Windows pixels at 100%, which match macOS points closely; S() is kept so the code reads the same.
    static func S(_ v: Double) -> CGFloat { return CGFloat(v) }
    static func S(_ v: Int) -> CGFloat { return CGFloat(v) }

    static func hex(_ h: String) -> NSColor {
        var s = h
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt32(s, radix: 16) ?? 0
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    /// One complete color scheme.
    final class ColorSet {
        let name: String, title: String
        let isDark: Bool
        let bg, card, field, fieldHi, border, borderHi: NSColor
        let text, muted, faint, ink, logo: NSColor
        let fill, fillHi, fillLo, onFill: NSColor
        let fillEdge: NSColor?         // outline for filled controls when the fill is close to the background
        let green, amber, red, breakColor: NSColor
        let palette: [NSColor]
        init(name: String, title: String, isDark: Bool, c: [String: String], fillEdge: String?, palette: [String]) {
            self.name = name; self.title = title; self.isDark = isDark
            bg = hex(c["bg"]!); card = hex(c["card"]!); field = hex(c["field"]!); fieldHi = hex(c["fieldHi"]!)
            border = hex(c["border"]!); borderHi = hex(c["borderHi"]!)
            text = hex(c["text"]!); muted = hex(c["muted"]!); faint = hex(c["faint"]!); ink = hex(c["ink"]!); logo = hex(c["logo"]!)
            fill = hex(c["fill"]!); fillHi = hex(c["fillHi"]!); fillLo = hex(c["fillLo"]!); onFill = hex(c["onFill"]!)
            self.fillEdge = fillEdge.map { hex($0) }
            green = hex(c["green"]!); amber = hex(c["amber"]!); red = hex(c["red"]!); breakColor = hex(c["break"]!)
            self.palette = palette.map { hex($0) }
        }
    }

    static let names = ["dark", "light", "yellow"]

    static func get(_ name: String?) -> ColorSet {
        switch (name ?? "").lowercased() {
        case "light":
            // MOM white: #F5F5F5 background, black type, MOM yellow for the things you press.
            return ColorSet(name: "light", title: "Light", isDark: false, c: [
                "bg": "#F5F5F5", "card": "#FFFFFF", "field": "#FCFCFC", "fieldHi": "#EDEDED", "border": "#D9D9D9", "borderHi": "#ABABAB",
                "text": "#0A0A0A", "muted": "#525252", "faint": "#6B6B6B", "ink": "#000000", "logo": "#0A0A0A",
                "fill": "#FFD915", "fillHi": "#F7D000", "fillLo": "#E8C300", "onFill": "#000000",
                "green": "#117A45", "amber": "#9A5B00", "red": "#C42B2B", "break": "#7A8396"], fillEdge: "#D4B200",
                palette: ["#E8590C", "#1F6FEB", "#13975A", "#8E44D6", "#C27C00", "#E0306A", "#0E9AA7", "#5E9E1A", "#5B4FE0", "#C46A3A"])
        case "yellow":
            // MOM yellow everywhere, black type and black buttons — like the logo, inverted.
            return ColorSet(name: "yellow", title: "MOM Yellow", isDark: false, c: [
                "bg": "#FFD915", "card": "#FFE14A", "field": "#FFF2A8", "fieldHi": "#FFF8D4", "border": "#D6B400", "borderHi": "#8C7500",
                "text": "#000000", "muted": "#3A3000", "faint": "#594C00", "ink": "#0A0A0A", "logo": "#000000",
                "fill": "#000000", "fillHi": "#2A2A2A", "fillLo": "#000000", "onFill": "#FFD915",
                "green": "#0A6635", "amber": "#6E4000", "red": "#A31F1F", "break": "#4A5263"], fillEdge: nil,
                palette: ["#C2410C", "#1D4ED8", "#047857", "#7E22CE", "#8A5A00", "#BE123C", "#0E7490", "#3F6212", "#4338CA", "#7C2D12"])
        default:
            // MOM brand: black, MOM yellow, #F5F5F5 white. Greys are neutral (no tint) to sit with the brand colors.
            return ColorSet(name: "dark", title: "Dark", isDark: true, c: [
                "bg": "#000000", "card": "#0E0E0E", "field": "#171717", "fieldHi": "#202020", "border": "#2B2B2B", "borderHi": "#474747",
                "text": "#F5F5F5", "muted": "#A6A6A6", "faint": "#7A7A7A", "ink": "#FFD915", "logo": "#FFD915",
                "fill": "#FFD915", "fillHi": "#FFE45C", "fillLo": "#E6C200", "onFill": "#000000",
                "green": "#3DD68C", "amber": "#F2B84B", "red": "#F0625D", "break": "#8A93A8"], fillEdge: nil,
                palette: ["#FF7A45", "#5B9DFF", "#3DD68C", "#C77DFF", "#F2B84B", "#FF5C8A", "#39C5CF", "#A3E05B", "#9A8CFF", "#E8A07A"])
        }
    }

    static private(set) var current = get("dark")
    static func apply(_ name: String) { current = get(name) }

    static var isDark: Bool { return current.isDark }
    static var bg: NSColor { return current.bg }
    static var card: NSColor { return current.card }
    static var field: NSColor { return current.field }
    static var fieldHi: NSColor { return current.fieldHi }
    static var border: NSColor { return current.border }
    static var borderHi: NSColor { return current.borderHi }
    static var text: NSColor { return current.text }
    static var muted: NSColor { return current.muted }
    static var faint: NSColor { return current.faint }
    static var ink: NSColor { return current.ink }
    static var logo: NSColor { return current.logo }
    static var fill: NSColor { return current.fill }
    static var fillHi: NSColor { return current.fillHi }
    static var fillLo: NSColor { return current.fillLo }
    static var onFill: NSColor { return current.onFill }
    static var fillEdge: NSColor? { return current.fillEdge }
    static var green: NSColor { return current.green }
    static var amber: NSColor { return current.amber }
    static var red: NSColor { return current.red }
    static var breakColor: NSColor { return current.breakColor }

    /// Hover / selected tints for list rows, on any surface and in any theme.
    static func hover(_ surface: NSColor) -> NSColor { return mix(surface, text, isDark ? 0.06 : 0.05) }
    static func selected(_ surface: NSColor) -> NSColor { return mix(surface, text, isDark ? 0.10 : 0.09) }
    /// Edge for a filled control (tick box, slider knob, primary button) so it reads on light backgrounds.
    static var fillStroke: NSColor { return fillEdge ?? fill }

    static func projectColor(_ i: Int) -> NSColor { let p = current.palette; let n = p.count; return p[((i % n) + n) % n] }

    static func mix(_ a: NSColor, _ b: NSColor, _ t: CGFloat) -> NSColor {
        let x = a.usingColorSpace(.sRGB) ?? a, y = b.usingColorSpace(.sRGB) ?? b
        return NSColor(srgbRed: x.redComponent + (y.redComponent - x.redComponent) * t,
                       green: x.greenComponent + (y.greenComponent - x.greenComponent) * t,
                       blue: x.blueComponent + (y.blueComponent - x.blueComponent) * t, alpha: 1)
    }

    static var appearance: NSAppearance? { return NSAppearance(named: isDark ? .darkAqua : .aqua) }

    // MARK: fonts — Windows point sizes at 96 dpi, so 10pt there = 13.3pt here

    private static var fonts: [String: NSFont] = [:]
    static func F(_ pt: Double, _ bold: Bool = false) -> NSFont {
        let key = "\(pt)\(bold ? "b" : "")"
        if let f = fonts[key] { return f }
        let f = NSFont.systemFont(ofSize: CGFloat(pt * 4.0 / 3.0), weight: bold ? .semibold : .regular)
        fonts[key] = f
        return f
    }
    static func mono(_ pt: Double) -> NSFont { return NSFont.monospacedDigitSystemFont(ofSize: CGFloat(pt * 4.0 / 3.0), weight: .regular) }
}

// MARK: - drawing

enum Align { case left, center, right }

enum G {
    static func round(_ r: CGRect, _ rad: CGFloat) -> NSBezierPath {
        let k = max(0.1, min(rad, min(r.width, r.height) / 2))
        return NSBezierPath(roundedRect: r, xRadius: k, yRadius: k)
    }
    static func fillRound(_ c: NSColor, _ r: CGRect, _ rad: CGFloat) {
        if r.width <= 0 || r.height <= 0 { return }
        c.setFill()
        round(r, rad).fill()
    }
    static func strokeRound(_ c: NSColor, _ r: CGRect, _ rad: CGFloat, _ w: CGFloat = 1) {
        c.setStroke()
        let p = round(r.insetBy(dx: w / 2 - 0.5 > 0 ? w / 2 - 0.5 : 0, dy: w / 2 - 0.5 > 0 ? w / 2 - 0.5 : 0), rad)
        p.lineWidth = w
        p.stroke()
    }
    static func fillRect(_ c: NSColor, _ r: CGRect) { c.setFill(); NSBezierPath(rect: r).fill() }
    static func dot(_ c: NSColor, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
        c.setFill()
        NSBezierPath(ovalIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)).fill()
    }
    static func ring(_ c: NSColor, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ w: CGFloat = 1) {
        c.setStroke()
        let p = NSBezierPath(ovalIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        p.lineWidth = w
        p.stroke()
    }
    static func line(_ c: NSColor, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ w: CGFloat = 1, round: Bool = false) {
        c.setStroke()
        let p = NSBezierPath()
        p.move(to: CGPoint(x: x0, y: y0))
        p.line(to: CGPoint(x: x1, y: y1))
        p.lineWidth = w
        if round { p.lineCapStyle = .round }
        p.stroke()
    }
    static func polyline(_ c: NSColor, _ pts: [CGPoint], _ w: CGFloat, close: Bool = false) {
        guard let f = pts.first else { return }
        c.setStroke()
        let p = NSBezierPath()
        p.move(to: f)
        for q in pts.dropFirst() { p.line(to: q) }
        if close { p.close() }
        p.lineWidth = w
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        p.stroke()
    }

    private static func attrs(_ font: NSFont, _ color: NSColor, _ align: Align, wrap: Bool) -> [NSAttributedString.Key: Any] {
        let ps = NSMutableParagraphStyle()
        ps.lineBreakMode = wrap ? .byWordWrapping : .byTruncatingTail
        ps.alignment = align == .center ? .center : align == .right ? .right : .left
        return [.font: font, .foregroundColor: color, .paragraphStyle: ps]
    }

    /// One line, cut with "…" when it doesn't fit; vertically centred in r unless top is set.
    static func text(_ s: String, _ font: NSFont, _ color: NSColor, _ r: CGRect, align: Align = .left, top: Bool = false) {
        if s.isEmpty || r.width <= 1 { return }
        let a = NSAttributedString(string: s, attributes: attrs(font, color, align, wrap: false))
        let h = ceil(font.ascender - font.descender + font.leading)
        let y = top ? r.minY : r.minY + (r.height - h) / 2
        a.draw(with: CGRect(x: r.minX, y: y, width: r.width, height: h), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }

    /// Word-wrapped text inside r (top-aligned).
    static func wrap(_ s: String, _ font: NSFont, _ color: NSColor, _ r: CGRect, align: Align = .left) {
        if s.isEmpty { return }
        let a = NSAttributedString(string: s, attributes: attrs(font, color, align, wrap: true))
        a.draw(with: r, options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine], context: nil)
    }

    static func measure(_ s: String, _ font: NSFont) -> CGSize {
        let sz = (s as NSString).size(withAttributes: [.font: font])
        return CGSize(width: ceil(sz.width), height: ceil(font.ascender - font.descender + font.leading))
    }
    static func width(_ s: String, _ font: NSFont) -> CGFloat { return measure(s, font).width }

    static func wrapHeight(_ s: String, _ font: NSFont, _ w: CGFloat) -> CGFloat {
        if s.isEmpty { return 0 }
        let a = NSAttributedString(string: s, attributes: attrs(font, .black, .left, wrap: true))
        let r = a.boundingRect(with: CGSize(width: w, height: 100000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return ceil(r.height)
    }

    static func save() { NSGraphicsContext.saveGraphicsState() }
    static func restore() { NSGraphicsContext.restoreGraphicsState() }
    static func clip(_ r: CGRect) { NSBezierPath(rect: r).addClip() }
}

// MARK: - base view (flipped: y grows downward, like the Windows layout code)

class View: NSView {
    override var isFlipped: Bool { return true }
    /// Optional drawing closure (for simple painted panels).
    var paint: ((CGRect) -> Void)?
    var backColor: (() -> NSColor)?
    var onClick: ((CGPoint) -> Void)?

    override init(frame: NSRect) { super.init(frame: frame) }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Lays out children whenever the size changes (manual layout, no Auto Layout).
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutChildren()
    }
    func layoutChildren() {}

    override func draw(_ dirtyRect: NSRect) {
        if let b = backColor { b().setFill(); NSBezierPath(rect: bounds).fill() }
        paint?(bounds)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }
    override func mouseDown(with event: NSEvent) {
        if let c = onClick { c(convert(event.locationInWindow, from: nil)) } else { super.mouseDown(with: event) }
    }

    var x: CGFloat { get { return frame.minX } set { frame.origin.x = newValue } }
    var y: CGFloat { get { return frame.minY } set { frame.origin.y = newValue } }
    var w: CGFloat { get { return frame.width } set { frame.size.width = newValue } }
    var h: CGFloat { get { return frame.height } set { frame.size.height = newValue } }
    var right: CGFloat { return frame.maxX }
    var bottom: CGFloat { return frame.maxY }
    func at(_ x: CGFloat, _ y: CGFloat) { frame.origin = CGPoint(x: x, y: y) }

    /// Repaints this view and everything in it (after a theme change).
    func repaintAll() { View.repaint(self) }
    static func repaint(_ v: NSView) {
        v.needsDisplay = true
        if let t = v as? Themed { t.themeChanged() }
        for s in v.subviews { repaint(s) }
    }
}

/// Views that need more than a repaint when the theme changes (text field colors and such).
protocol Themed: AnyObject { func themeChanged() }

/// Hover tracking for buttons and rows. Works in panels that aren't key, too.
class HoverView: View {
    var hover = false
    var hand = true
    private var area: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = area { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(a)
        area = a
    }
    override func mouseEntered(with event: NSEvent) { hover = true; needsDisplay = true; hoverChanged() }
    override func mouseExited(with event: NSEvent) { hover = false; needsDisplay = true; hoverChanged() }
    func hoverChanged() {}
    override func resetCursorRects() { if hand { addCursorRect(bounds, cursor: .pointingHand) } }
}

// MARK: - label

final class Label: View {
    var text: String { didSet { if text != oldValue { needsDisplay = true } } }
    var font: NSFont { didSet { needsDisplay = true } }
    var color: () -> NSColor
    var align = Align.left
    var wraps = false
    var tip: String? { didSet { toolTip = tip } }

    init(_ text: String, _ font: NSFont, _ color: @escaping () -> NSColor) {
        self.text = text; self.font = font; self.color = color
        super.init(frame: .zero)
        sizeToFit()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// One line, as wide as the text.
    func sizeToFit() {
        let sz = G.measure(text, font)
        frame.size = CGSize(width: sz.width + 2, height: sz.height)
        wraps = false
    }
    /// Wraps within maxW; the height grows to show every line.
    func wrap(_ maxW: CGFloat) {
        let one = G.measure(text, font)
        if one.width + 2 <= maxW { frame.size = CGSize(width: one.width + 2, height: one.height); wraps = false; return }
        frame.size = CGSize(width: maxW, height: max(one.height, G.wrapHeight(text, font, maxW)))
        wraps = true
    }
    var preferredWidth: CGFloat { return G.width(text, font) + 2 }

    override func draw(_ dirtyRect: NSRect) {
        if wraps { G.wrap(text, font, color(), bounds, align: align) }
        else { G.text(text, font, color(), bounds, align: align) }
    }
    override func hitTest(_ point: NSPoint) -> NSView? { return onClick == nil && tip == nil ? nil : super.hitTest(point) }
}

// MARK: - buttons

/// Primary = filled · Secondary = outlined · Subtle = outlined, quieter text · Ghost = text only · Danger = red text.
enum BtnKind { case primary, secondary, subtle, ghost, danger }

final class FlatButton: HoverView {
    var title: String { didSet { needsDisplay = true } }
    var kind: BtnKind { didSet { font = Theme.F(9.75, kind == .primary); needsDisplay = true } }
    var font: NSFont { didSet { needsDisplay = true } }
    var enabled = true { didSet { needsDisplay = true } }
    var action: (() -> Void)?
    /// Stepper mode: fires on every mouse-down, and keeps firing while held.
    var pressed: (() -> Void)?
    /// Optional little icon drawn left of the text (gets the text color).
    var glyph: ((CGRect, NSColor) -> Void)?
    private var press = false
    private var repeatTimer: Timer?

    init(_ title: String, _ kind: BtnKind = .secondary) {
        self.title = title; self.kind = kind; self.font = Theme.F(9.75, kind == .primary)
        super.init(frame: CGRect(x: 0, y: 0, width: 90, height: 34))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private var glyphW: CGFloat { return glyph == nil ? 0 : 20 }

    @discardableResult
    func fit(_ padX: Double = 14) -> FlatButton {
        w = G.width(title, font) + CGFloat(padX) * 2 + glyphW
        return self
    }

    override func mouseDown(with event: NSEvent) {
        guard enabled else { return }
        press = true; needsDisplay = true
        if let p = pressed {
            p()
            repeatTimer?.invalidate()
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                guard let s = self, s.press else { return }
                s.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.11, repeats: true) { [weak s] t in
                    guard let s2 = s, s2.press, let p2 = s2.pressed else { t.invalidate(); return }
                    p2()
                }
            }
        }
    }
    override func mouseUp(with event: NSEvent) {
        let wasPressed = press
        press = false; repeatTimer?.invalidate(); repeatTimer = nil; needsDisplay = true
        guard enabled, wasPressed else { return }
        let p = convert(event.locationInWindow, from: nil)
        if bounds.contains(p) && pressed == nil { action?() }
    }
    override func hoverChanged() { if !hover { press = false; repeatTimer?.invalidate(); repeatTimer = nil } }

    override func draw(_ dirtyRect: NSRect) {
        var fill: NSColor?, fg = Theme.text, border: NSColor?
        let back = Theme.bg
        switch kind {
        case .primary:
            fill = press ? Theme.fillLo : hover ? Theme.fillHi : Theme.fill; fg = Theme.onFill
            border = Theme.fillEdge
        case .secondary:
            fill = press ? Theme.border : hover ? Theme.fieldHi : Theme.field; border = hover ? Theme.borderHi : Theme.border
        case .subtle:
            fill = press ? Theme.fieldHi : hover ? Theme.field : Theme.mix(back, Theme.field, 0.5)
            border = hover ? Theme.borderHi : Theme.border; fg = hover ? Theme.text : Theme.muted
        case .ghost:
            fill = press ? Theme.mix(back, Theme.text, 0.14) : hover ? Theme.mix(back, Theme.text, 0.08) : nil
            fg = hover ? Theme.text : Theme.muted
        case .danger:
            fill = hover ? Theme.mix(back, Theme.red, 0.16) : nil; fg = Theme.red
        }
        if !enabled { fg = Theme.faint; if kind == .primary { fill = Theme.field; border = Theme.border } }
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        if let f = fill { G.fillRound(f, r, Theme.radius) }
        if let b = border { G.strokeRound(b, r, Theme.radius) }
        if let g = glyph {
            let tw = G.width(title, font), x = (w - tw - glyphW) / 2
            g(CGRect(x: x, y: (h - 14) / 2, width: 14, height: 14), fg)
            G.text(title, font, fg, CGRect(x: x + glyphW, y: 0, width: tw + 2, height: h))
        } else {
            G.text(title, font, fg, bounds, align: .center)
        }
    }
}

// MARK: - text field

/// Rounded input with a borderless text field inside.
final class Field: HoverView, NSTextFieldDelegate, Themed {
    let box: FieldText
    let subtle: Bool
    var error = false { didSet { if error != oldValue { needsDisplay = true } } }
    var changed: (() -> Void)?
    /// Keys the field doesn't handle itself: "up", "down", "enter", "esc", "tab", "backtab", "shift-up", "shift-down". Return true when used.
    var key: ((String) -> Bool)?
    var focusChanged: ((Bool) -> Void)?
    var focused = false
    private let align: Align

    init(_ pt: Double = 10.5, align: Align = .left, subtle: Bool = false) {
        self.subtle = subtle
        self.align = align
        box = FieldText(frame: .zero)
        super.init(frame: CGRect(x: 0, y: 0, width: 200, height: 36))
        hand = false
        box.isBordered = false
        box.isBezeled = false
        box.drawsBackground = false
        box.focusRingType = .none
        box.font = Theme.F(pt)
        box.alignment = align == .center ? .center : .left
        box.usesSingleLineMode = true
        box.cell?.isScrollable = true
        box.cell?.wraps = false
        box.delegate = self
        box.owner = self
        addSubview(box)
        themeChanged()
        layoutChildren()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    var value: String {
        get { return box.stringValue }
        set { box.stringValue = newValue }
    }
    var cue: String = "" { didSet { updateCue() } }

    private func updateCue() {
        box.placeholderAttributedString = NSAttributedString(string: cue, attributes: [.foregroundColor: Theme.faint, .font: box.font ?? Theme.F(10)])
    }

    func themeChanged() {
        box.textColor = Theme.text
        updateCue()
        if let ed = box.currentEditor() as? NSTextView { ed.insertionPointColor = Theme.text }
        needsDisplay = true
    }

    private var fillColor: NSColor { return subtle ? Theme.mix(Theme.bg, Theme.field, 0.55) : Theme.field }

    override func layoutChildren() {
        let px: CGFloat = 11
        let fh = ceil((box.font?.ascender ?? 12) - (box.font?.descender ?? -3)) + 4
        box.frame = CGRect(x: px, y: (h - fh) / 2, width: max(10, w - px * 2), height: fh)
    }

    override func mouseDown(with event: NSEvent) { focus() }

    func focus() {
        _ = window?.makeFirstResponder(box)
    }
    func selectAll() { box.currentEditor()?.selectAll(nil) }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        G.fillRound(fillColor, r, Theme.radius)
        let bc: NSColor? = error ? Theme.red : focused ? Theme.ink : hover ? Theme.borderHi : subtle ? nil : Theme.border
        if let c = bc { G.strokeRound(c, r, Theme.radius, (focused || error) ? 1.5 : 1) }
    }

    func setFocused(_ f: Bool) {
        if focused == f { return }
        focused = f
        needsDisplay = true
        if f, let ed = box.currentEditor() as? NSTextView { ed.insertionPointColor = Theme.text }
        focusChanged?(f)
    }

    // NSTextFieldDelegate
    func controlTextDidChange(_ obj: Notification) { error = false; changed?() }
    func controlTextDidEndEditing(_ obj: Notification) { setFocused(false) }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        guard let name = Platform.editCommand(sel) else { return false }
        return key?(name) ?? false
    }

}

/// The text field inside a Field: tells its owner about focus, and selects everything when entered.
final class FieldText: NSTextField {
    weak var owner: Field?
    var wheel: ((CGFloat) -> Void)?
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {
            owner?.setFocused(true)
            DispatchQueue.main.async { [weak self] in self?.currentEditor()?.selectAll(nil) }
        }
        return ok
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }
    override func scrollWheel(with event: NSEvent) {
        if let w = wheel, event.scrollingDeltaY != 0 { w(event.scrollingDeltaY) } else { super.scrollWheel(with: event) }
    }
}

// MARK: - small controls

/// Small on/off pill ("Break").
final class PillToggle: HoverView {
    var title: String { didSet { needsDisplay = true } }
    var on = false { didSet { needsDisplay = true } }
    var toggled: (() -> Void)?
    let font = Theme.F(9)
    init(_ title: String) { self.title = title; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError("not used") }
    override func mouseDown(with event: NSEvent) { on = !on; toggled?() }
    override func draw(_ dirtyRect: NSRect) {
        let back = Theme.bg
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let rad = r.height / 2
        if on { G.fillRound(Theme.mix(back, Theme.breakColor, 0.32), r, rad) } else if hover { G.fillRound(Theme.hover(back), r, rad) }
        G.strokeRound(on ? Theme.breakColor : hover ? Theme.borderHi : Theme.border, r, rad)
        let d: CGFloat = 4, cx: CGFloat = 13, cy = h / 2
        if on { G.dot(Theme.text, cx, cy, d) } else { G.ring(Theme.muted, cx, cy, d) }
        G.text(title, font, on ? Theme.text : Theme.muted, CGRect(x: 24, y: 0, width: w - 28, height: h))
    }
}

/// Themed checkbox: yellow box with a black tick.
final class FlatCheck: HoverView {
    var title: String { didSet { needsDisplay = true } }
    var on: Bool { didSet { if on != oldValue { needsDisplay = true; changed?() } } }
    var enabled = true { didSet { needsDisplay = true } }
    var changed: (() -> Void)?
    let font = Theme.F(10)

    init(_ title: String, _ value: Bool) {
        self.title = title; self.on = value
        super.init(frame: .zero)
        let sz = G.measure(title, font)
        frame.size = CGSize(width: 28 + sz.width + 4, height: max(26, sz.height + 6))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Wraps the label within maxW (longer languages).
    func limit(_ maxW: CGFloat) {
        if w <= maxW { return }
        let th = G.wrapHeight(title, font, maxW - 32)
        frame.size = CGSize(width: maxW, height: max(26, th + 6))
    }

    override func mouseDown(with event: NSEvent) { if enabled { on = !on } }
    override func draw(_ dirtyRect: NSRect) {
        let b: CGFloat = 18, y0: CGFloat = min((h - b) / 2, 4)
        let box = CGRect(x: 1, y: h <= 30 ? (h - b) / 2 : y0, width: b, height: b)
        let edge = !enabled ? Theme.border : on ? Theme.fillStroke : hover ? Theme.muted : Theme.borderHi
        G.fillRound(on && enabled ? Theme.fill : Theme.field, box, 3)
        G.strokeRound(edge, box, 3)
        if on {
            G.polyline(enabled ? Theme.onFill : Theme.faint, [CGPoint(x: box.minX + b * 0.24, y: box.minY + b * 0.52),
                                                             CGPoint(x: box.minX + b * 0.43, y: box.minY + b * 0.71),
                                                             CGPoint(x: box.minX + b * 0.77, y: box.minY + b * 0.31)], 2)
        }
        let tr = CGRect(x: 28, y: 0, width: w - 28, height: h)
        if h > 30 { G.wrap(title, font, enabled ? Theme.text : Theme.faint, tr.insetBy(dx: 0, dy: 3)) }
        else { G.text(title, font, enabled ? Theme.text : Theme.faint, tr) }
    }
}

/// Themed number input: [−] value [+].
final class Stepper: View {
    let box: Field
    let minus: FlatButton, plus: FlatButton
    let lo: Int, hi: Int, step: Int
    private var v: Int
    var changed: (() -> Void)?

    var value: Int {
        get { commit(); return v }
        set { v = max(lo, min(hi, newValue)); box.value = String(v) }
    }

    init(_ value: Int, _ lo: Int, _ hi: Int, _ step: Int) {
        self.lo = lo; self.hi = hi; self.step = step; self.v = value
        box = Field(10.5, align: .center)
        minus = FlatButton("−"); minus.font = Theme.F(12)
        plus = FlatButton("+"); plus.font = Theme.F(12)
        super.init(frame: CGRect(x: 0, y: 0, width: 146, height: 34))
        minus.pressed = { [weak self] in self?.bump(-1) }
        plus.pressed = { [weak self] in self?.bump(1) }
        box.key = { [weak self] k in
            if k == "up" { self?.bump(1); return true }
            if k == "down" { self?.bump(-1); return true }
            return false
        }
        box.box.wheel = { [weak self] d in self?.bump(d > 0 ? 1 : -1) }
        box.focusChanged = { [weak self] f in if !f { self?.commit() } }
        addSubview(minus); addSubview(box); addSubview(plus)
        self.value = value
        layoutChildren()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private func bump(_ dir: Int) { commit(); value = v + dir * step; changed?() }

    private func commit() {
        if let n = Int(box.value.trimmingCharacters(in: .whitespaces)) { v = max(lo, min(hi, n)) }
        if box.value != String(v) { box.value = String(v) }
    }

    override func layoutChildren() {
        let bw = h
        minus.frame = CGRect(x: 0, y: 0, width: bw, height: h)
        plus.frame = CGRect(x: w - bw, y: 0, width: bw, height: h)
        box.frame = CGRect(x: bw + 4, y: 0, width: w - bw * 2 - 8, height: h)
    }
}

/// Themed slider (volume).
final class Slider: HoverView {
    var lo = 0, hi = 100
    var value = 0 { didSet { needsDisplay = true } }
    var changed: (() -> Void)?
    private var drag = false
    private var x0: CGFloat { return 8 }
    private var x1: CGFloat { return w - 8 }

    private func set(from x: CGFloat) {
        let t = max(0, min(1, (x - x0) / max(1, x1 - x0)))
        let n = Int((CGFloat(lo) + t * CGFloat(hi - lo)).rounded())
        if n != value { value = n; changed?() }
    }
    override func mouseDown(with event: NSEvent) { drag = true; set(from: convert(event.locationInWindow, from: nil).x) }
    override func mouseDragged(with event: NSEvent) { if drag { set(from: convert(event.locationInWindow, from: nil).x) } }
    override func mouseUp(with event: NSEvent) { drag = false; needsDisplay = true }
    override func scrollWheel(with event: NSEvent) {
        let d = event.scrollingDeltaY
        if d == 0 { return }
        value = max(lo, min(hi, value + (d > 0 ? 5 : -5)))
        changed?()
    }
    override func draw(_ dirtyRect: NSRect) {
        let cy = h / 2, t = CGFloat(value - lo) / CGFloat(max(1, hi - lo))
        let x = x0 + (x1 - x0) * t
        G.fillRound(Theme.fieldHi, CGRect(x: x0, y: cy - 2, width: x1 - x0, height: 4), 2)
        G.fillRound(Theme.fill, CGRect(x: x0, y: cy - 2, width: max(1, x - x0), height: 4), 2)
        let r: CGFloat = hover || drag ? 8 : 7
        G.dot(Theme.fill, x, cy, r)
        if let e = Theme.fillEdge { G.ring(e, x, cy, r) }
        G.dot(Theme.onFill, x, cy, 2.5)
    }
}

// MARK: - autocomplete list

struct Choice {
    var name: String
    var detail: String?
    var color: NSColor
    var isHint = false
}

/// Inline autocomplete list shown under the active project row.
final class SuggestList: HoverView {
    var items: [Choice] = [] { didSet { needsDisplay = true } }
    var sel = -1 { didSet { needsDisplay = true } }
    var query = ""
    var picked: ((Choice) -> Void)?
    let itemH: CGFloat = 32
    let pad: CGFloat = 4

    var preferredHeight: CGFloat { return CGFloat(items.count) * itemH + pad * 2 }
    var hasSelectable: Bool { return items.contains { !$0.isHint } }
    var current: Choice? { return sel >= 0 && sel < items.count && !items[sel].isHint ? items[sel] : nil }

    func moveSel(_ d: Int) {
        if !hasSelectable { return }
        let n = items.count
        var i = sel < 0 ? (d > 0 ? -1 : n) : sel
        repeat { i = (i + d + n) % n } while items[i].isHint
        sel = i
    }

    private func index(at p: CGPoint) -> Int {
        let i = Int(floor((p.y - pad) / itemH))
        return p.y >= pad && i >= 0 && i < items.count ? i : -1
    }
    override func mouseMoved(with event: NSEvent) {
        let i = index(at: convert(event.locationInWindow, from: nil))
        if i >= 0 && !items[i].isHint && i != sel { sel = i }
    }
    override func mouseDown(with event: NSEvent) {
        let i = index(at: convert(event.locationInWindow, from: nil))
        if i >= 0 && !items[i].isHint { picked?(items[i]) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = bounds.insetBy(dx: 0.5, dy: 0.5)
        G.fillRound(Theme.card, box, Theme.radius + 2)
        G.strokeRound(Theme.border, box, Theme.radius + 2)
        let fName = Theme.F(10), fHi = Theme.F(10, true), fDet = Theme.F(8.75)
        for (i, it) in items.enumerated() {
            let r = CGRect(x: pad, y: pad + CGFloat(i) * itemH, width: w - pad * 2, height: itemH)
            if it.isHint {
                G.text(it.name, Theme.F(9.25), Theme.muted, CGRect(x: r.minX + 12, y: r.minY, width: r.width - 24, height: r.height))
                continue
            }
            if i == sel { G.fillRound(Theme.selected(Theme.card), r, Theme.radius - 1) }
            G.dot(it.color, r.minX + 14, r.midY, 4)
            let det = it.detail ?? ""
            let detW = det.isEmpty ? 0 : G.width(det, fDet) + 12
            G.text(det, fDet, Theme.faint, CGRect(x: r.maxX - detW, y: r.minY, width: max(0, detW - 10), height: r.height), align: .right)
            let nameR = CGRect(x: r.minX + 28, y: r.minY, width: r.width - 28 - detW - 4, height: r.height)
            SuggestList.drawHighlighted(it.name, query, fName, fHi, i == sel ? Theme.text : Theme.mix(Theme.muted, Theme.text, 0.5), nameR)
        }
    }

    static func drawHighlighted(_ name: String, _ q0: String, _ f: NSFont, _ fHi: NSFont, _ c: NSColor, _ r: CGRect) {
        let q = q0.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, let range = name.range(of: q, options: .caseInsensitive) else { G.text(name, f, c, r); return }
        let a = String(name[..<range.lowerBound]), b = String(name[range]), z = String(name[range.upperBound...])
        var x = r.minX
        if !a.isEmpty { G.text(a, f, c, CGRect(x: x, y: r.minY, width: r.maxX - x, height: r.height)); x += G.width(a, f) }
        G.text(b, fHi, Theme.ink, CGRect(x: x, y: r.minY, width: max(0, r.maxX - x), height: r.height)); x += G.width(b, fHi)
        if !z.isEmpty && x < r.maxX { G.text(z, f, c, CGRect(x: x, y: r.minY, width: r.maxX - x, height: r.height)) }
    }
}

// MARK: - brand

/// The MOM wordmark, drawn from the vector path in the brand SVG.
enum Brand {
    // Path data from the brand SVG (viewBox 1080 × 1080).
    static let momPath =
        "M408.792 441.744V639H335.525V545.163L281.703 639H233.798L179.975 545.163V639H106.708V441.744H196.883L257.75 554.462L318.618 441.744H408.792Z" +
        "M538.569 641.818C451.776 641.818 414.58 608.848 414.58 540.09C414.58 471.614 451.776 438.926 538.569 438.926C625.08 438.926 662.558 471.896 662.558 540.09C662.558 608.566 625.08 641.818 538.569 641.818Z" +
        "M538.569 579.823C581.684 579.823 589.292 560.943 589.292 540.09C589.292 519.519 581.965 500.921 538.569 500.921C495.173 500.921 487.846 519.237 487.846 540.09C487.846 561.225 495.455 579.823 538.569 579.823Z" +
        "M973.206 441.744V639H899.939V545.163L846.117 639H798.212L744.389 545.163V639H671.122V441.744H761.296L822.164 554.462L883.032 441.744H973.206Z"
    static let x0: CGFloat = 106.708, y0: CGFloat = 438.926, x1: CGFloat = 973.206, y1: CGFloat = 641.818

    static func widthFor(_ height: CGFloat) -> CGFloat { return height * (x1 - x0) / (y1 - y0) }

    /// The path in SVG coordinates (y down), as a list of figures of points / curves.
    enum Seg { case move(CGPoint), line(CGPoint), curve(CGPoint, CGPoint, CGPoint), close }
    static let segs: [Seg] = {
        var out: [Seg] = []
        let re = try! NSRegularExpression(pattern: "[MLHVCZ]|-?\\d+(\\.\\d+)?", options: [])
        let s = momPath
        let toks = re.matches(in: s, options: [], range: NSRange(s.startIndex..., in: s)).map { String(s[Range($0.range, in: s)!]) }
        var i = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        func num() -> CGFloat { let v = CGFloat(Double(toks[i]) ?? 0); i += 1; return v }
        while i < toks.count {
            let t = toks[i]
            if let c = t.first, c.isLetter {
                cmd = c; i += 1
                if cmd == "Z" { out.append(.close); cur = start; continue }
            }
            switch cmd {
            case "M": cur = CGPoint(x: num(), y: num()); start = cur; out.append(.move(cur)); cmd = "L"
            case "L": cur = CGPoint(x: num(), y: num()); out.append(.line(cur))
            case "H": cur = CGPoint(x: num(), y: cur.y); out.append(.line(cur))
            case "V": cur = CGPoint(x: cur.x, y: num()); out.append(.line(cur))
            case "C":
                let a = CGPoint(x: num(), y: num()), b = CGPoint(x: num(), y: num()), n = CGPoint(x: num(), y: num())
                out.append(.curve(a, b, n)); cur = n
            default: i += 1
            }
        }
        return out
    }()

    /// The wordmark as a path with its left edge at x, top at y, the given height (flipped / y-down coordinates).
    static func path(x: CGFloat, y: CGFloat, height: CGFloat, flipped: Bool = true) -> NSBezierPath {
        let k = height / (y1 - y0)
        func tp(_ p: CGPoint) -> CGPoint {
            let px = x + (p.x - x0) * k
            let py = flipped ? y + (p.y - y0) * k : y + (y1 - p.y) * k
            return CGPoint(x: px, y: py)
        }
        let path = NSBezierPath()
        path.windingRule = .evenOdd     // the O's counter stays open
        for s in segs {
            switch s {
            case .move(let p): path.move(to: tp(p))
            case .line(let p): path.line(to: tp(p))
            case .curve(let a, let b, let n): path.curve(to: tp(n), controlPoint1: tp(a), controlPoint2: tp(b))
            case .close: path.close()
            }
        }
        return path
    }

    static func draw(_ c: NSColor, _ x: CGFloat, _ y: CGFloat, _ height: CGFloat) {
        c.setFill()
        path(x: x, y: y, height: height).fill()
    }
}

/// The MOM wordmark as a view.
final class Wordmark: View {
    var color: NSColor?    // nil = the theme's logo color
    init(_ height: CGFloat) {
        super.init(frame: CGRect(x: 0, y: 0, width: ceil(Brand.widthFor(height)) + 2, height: ceil(height) + 2))
    }
    required init?(coder: NSCoder) { fatalError("not used") }
    override func draw(_ dirtyRect: NSRect) { Brand.draw(color ?? Theme.logo, 1, 1, h - 2) }
    override func hitTest(_ point: NSPoint) -> NSView? { return nil }
}

/// Tiny line icons for buttons (14×14), drawn in the button's text color.
enum Glyphs {
    static func gear(_ r: CGRect, _ c: NSColor) {
        let cx = r.midX, cy = r.midY, s = r.width
        let ro = s * 0.47, ri = s * 0.34
        var pts: [CGPoint] = []
        for k in 0..<32 {
            // 8 teeth: each quarter-step alternates outer/inner radius, with a slight bevel
            let a = (Double(k) - 0.5) * Double.pi * 2 / 32 + Double.pi / 32
            let rad = (k % 4 == 1 || k % 4 == 2) ? ro : ri
            pts.append(CGPoint(x: cx + CGFloat(cos(a)) * rad, y: cy + CGFloat(sin(a)) * rad))
        }
        G.polyline(c, pts, 1.3, close: true)
        G.ring(c, cx, cy, s * 0.13, 1.3)
    }
    static func folder(_ r: CGRect, _ c: NSColor) {
        let x = r.minX + r.width * 0.04, y = r.minY + r.height * 0.16, w = r.width * 0.92, h = r.height * 0.70
        G.polyline(c, [CGPoint(x: x, y: y + h), CGPoint(x: x, y: y), CGPoint(x: x + w * 0.36, y: y), CGPoint(x: x + w * 0.48, y: y + h * 0.18),
                       CGPoint(x: x + w, y: y + h * 0.18), CGPoint(x: x + w, y: y + h)], 1.4, close: true)
        G.line(c, x, y + h * 0.36, x + w, y + h * 0.36, 1.4, round: true)
    }
    static func bars(_ r: CGRect, _ c: NSColor) {
        let bw = r.width * 0.2, gap = (r.width - bw * 3) / 2, bottom = r.maxY - r.height * 0.06
        let hs: [CGFloat] = [0.45, 0.88, 0.64]
        for i in 0..<3 {
            let hh = r.height * hs[i]
            G.fillRound(c, CGRect(x: r.minX + CGFloat(i) * (bw + gap), y: bottom - hh, width: bw, height: hh), bw / 2.5)
        }
    }
}

// MARK: - windows

/// A themed window. Content is a flipped view painted in the theme background.
class ThemedWindow: NSWindow {
    let canvas = View()
    var onClose: (() -> Void)?
    var keyHandler: ((String) -> Bool)?    // "enter" / "esc" when no field took them

    init(title: String, size: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        self.title = title
        isReleasedWhenClosed = false
        canvas.backColor = { Theme.bg }
        contentView = canvas
        applyTheme()
    }

    func applyTheme() {
        appearance = Theme.appearance
        backgroundColor = Theme.bg
        canvas.repaintAll()
    }

    func setContentSize(_ w: CGFloat, _ h: CGFloat) { setContentSize(CGSize(width: w, height: h)) }

    override func close() {
        super.close()
        let c = onClose
        onClose = nil
        c?()
    }

    override func cancelOperation(_ sender: Any?) {
        if keyHandler?("esc") == true { return }
        close()
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 { if keyHandler?("enter") == true { return } }
        if event.keyCode == 53 { if keyHandler?("esc") == true { return }; close(); return }
        let names: [UInt16: String] = [123: "left", 124: "right", 125: "down", 126: "up", 116: "pageup", 121: "pagedown"]
        if let n = names[event.keyCode], keyHandler?(n) == true { return }
        super.keyDown(with: event)
    }

    /// Centre on the screen with the mouse.
    func centerOnActiveScreen() {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { center(); return }
        let f = frame
        setFrameOrigin(CGPoint(x: vf.midX - f.width / 2, y: max(vf.minY, vf.midY - f.height / 2 + vf.height * 0.08)))
    }
}

/// A small themed hover bubble (for painted charts, where native tooltips can't follow the mouse).
final class TipBubble: View {
    private var text = ""
    private let font = Theme.F(9)
    func show(_ t: String, at p: CGPoint, in host: NSView) {
        if superview !== host { removeFromSuperview(); host.addSubview(self) }
        text = t
        let maxW: CGFloat = 360
        let one = G.measure(t, font)
        let tw = min(maxW, one.width + 2)
        let th = one.width + 2 > maxW ? G.wrapHeight(t, font, maxW) : one.height
        var x = p.x + 14, y = p.y + 18
        if x + tw + 20 > host.bounds.width { x = max(4, host.bounds.width - tw - 24) }
        if y + th + 14 > host.bounds.height { y = p.y - th - 24 }
        frame = CGRect(x: x, y: y, width: tw + 20, height: th + 14)
        isHidden = false
        needsDisplay = true
    }
    func hide() { if !isHidden { isHidden = true } }
    override func draw(_ dirtyRect: NSRect) {
        G.fillRect(Theme.card, bounds)
        G.strokeRound(Theme.borderHi, bounds.insetBy(dx: 0.5, dy: 0.5), 0)
        G.wrap(text, font, Theme.text, bounds.insetBy(dx: 10, dy: 7))
    }
    override func hitTest(_ point: NSPoint) -> NSView? { return nil }
}

/// Scroll amount for a wheel / trackpad event, in points.
func wheelDelta(_ e: NSEvent, line: CGFloat) -> CGFloat {
    return e.hasPreciseScrollingDeltas ? e.scrollingDeltaY : e.scrollingDeltaY * line
}

/// Small modal dialogs in the app's look: a yes/no question and a one-line text prompt.
enum Dialog {
    /// Returns true for OK.
    static func confirm(title: String, text: String, ok: String) -> Bool {
        let W: CGFloat = 440, pad: CGFloat = 22
        let win = ThemedWindow(title: title, size: CGSize(width: W, height: 200))
        let lbl = Label(text, Theme.F(10), { Theme.text })
        lbl.wrap(W - pad * 2)
        lbl.at(pad, pad)
        win.canvas.addSubview(lbl)
        var result = false
        let bOk = FlatButton(ok, .primary).fit(18)
        let bNo = FlatButton(L.tr("Cancel"), .ghost).fit(14)
        let by = lbl.bottom + 20
        bOk.at(W - pad - bOk.w, by)
        bNo.at(bOk.x - 8 - bNo.w, by)
        bOk.action = { result = true; NSApp.stopModal(); win.orderOut(nil) }
        bNo.action = { NSApp.stopModal(); win.orderOut(nil) }
        win.keyHandler = { k in
            if k == "enter" { result = true; NSApp.stopModal(); win.orderOut(nil); return true }
            if k == "esc" { NSApp.stopModal(); win.orderOut(nil); return true }
            return false
        }
        win.canvas.addSubview(bOk); win.canvas.addSubview(bNo)
        win.setContentSize(W, bOk.bottom + pad)
        win.centerOnActiveScreen()
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        _ = NSApp.runModal(for: win)
        win.orderOut(nil)
        return result
    }

    /// Returns the typed text, or nil when cancelled.
    static func input(title: String, prompt: String, value: String) -> String? {
        let W: CGFloat = 420, pad: CGFloat = 20
        let win = ThemedWindow(title: title, size: CGSize(width: W, height: 160))
        let lbl = Label(prompt, Theme.F(10), { Theme.muted })
        lbl.wrap(W - pad * 2)
        lbl.at(pad, pad)
        win.canvas.addSubview(lbl)
        let field = Field()
        field.frame = CGRect(x: pad, y: lbl.bottom + 10, width: W - pad * 2, height: 36)
        field.value = value
        win.canvas.addSubview(field)
        var result: String?
        let ok = FlatButton(L.tr("Save"), .primary).fit(18)
        let cancel = FlatButton(L.tr("Cancel"), .ghost).fit()
        let by = field.bottom + 18
        ok.at(W - pad - ok.w, by)
        cancel.at(ok.x - 8 - cancel.w, by)
        let done: (Bool) -> Void = { save in
            if save { result = field.value }
            NSApp.stopModal(); win.orderOut(nil)
        }
        ok.action = { done(true) }
        cancel.action = { done(false) }
        field.key = { k in
            if k == "enter" { done(true); return true }
            if k == "esc" { done(false); return true }
            return false
        }
        win.keyHandler = field.key
        win.canvas.addSubview(ok); win.canvas.addSubview(cancel)
        win.setContentSize(W, ok.bottom + pad)
        win.centerOnActiveScreen()
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        field.focus()
        _ = NSApp.runModal(for: win)
        win.orderOut(nil)
        return result
    }
}

/// Opens a file or folder in Finder / its app.
func openPath(_ url: URL) { _ = NSWorkspace.shared.open(url) }

/// Copies text to the clipboard. Returns false when it couldn't.
@discardableResult
func copyToClipboard(_ s: String) -> Bool {
    let pb = NSPasteboard.general
    _ = pb.clearContents()
    return pb.setString(s, forType: .string)
}
