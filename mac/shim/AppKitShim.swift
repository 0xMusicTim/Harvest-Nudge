// Linux-only stand-in for the slice of AppKit / Carbon / ApplicationServices the Mac app uses.
// It exists so the Mac sources can be type-checked on Linux before GitHub's Mac runners build them for real.
// Every declaration mirrors the real API's Swift signature; bodies do nothing. Never shipped.
#if !canImport(AppKit)
import Foundation

/// Selectors exist only with Objective-C; on Linux this stands in for the type.
public struct Selector: Equatable { public let name: String; public init(_ n: String) { name = n } }

public typealias NSRect = CGRect
public typealias NSPoint = CGPoint
public typealias NSSize = CGSize
public func NSMouseInRect(_ p: NSPoint, _ r: NSRect, _ flipped: Bool) -> Bool { return r.contains(p) }
public func NSApplicationMain(_ argc: Int32, _ argv: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32 { return 0 }

open class NSColorSpace: NSObject { public static let sRGB = NSColorSpace(); public static let deviceRGB = NSColorSpace() }

open class NSColor: NSObject {
    public init(srgbRed: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    public init(calibratedRed: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    public init(white: CGFloat, alpha: CGFloat) {}
    open func usingColorSpace(_ space: NSColorSpace) -> NSColor? { return self }
    open var redComponent: CGFloat { return 0 }
    open var greenComponent: CGFloat { return 0 }
    open var blueComponent: CGFloat { return 0 }
    open var alphaComponent: CGFloat { return 1 }
    open func withAlphaComponent(_ a: CGFloat) -> NSColor { return self }
    open func setFill() {}
    open func setStroke() {}
    open func set() {}
    open var cgColor: CGColor { return CGColor() }
    public static var black: NSColor { return NSColor(white: 0, alpha: 1) }
    public static var white: NSColor { return NSColor(white: 1, alpha: 1) }
    public static var clear: NSColor { return NSColor(white: 0, alpha: 0) }
    public static var labelColor: NSColor { return NSColor(white: 0, alpha: 1) }
}
open class CGColor {}

open class NSFont: NSObject {
    private var size: CGFloat = 13
    convenience init(size: CGFloat) { self.init(); self.size = size }
    public struct Weight: Hashable { public let rawValue: CGFloat; public init(rawValue: CGFloat) { self.rawValue = rawValue }
        public static let regular = Weight(rawValue: 0), medium = Weight(rawValue: 0.23), semibold = Weight(rawValue: 0.3), bold = Weight(rawValue: 0.4) }
    open class func systemFont(ofSize: CGFloat, weight: NSFont.Weight) -> NSFont { return NSFont(size: ofSize) }
    open class func systemFont(ofSize: CGFloat) -> NSFont { return NSFont(size: ofSize) }
    open class func boldSystemFont(ofSize: CGFloat) -> NSFont { return NSFont(size: ofSize) }
    open class func monospacedDigitSystemFont(ofSize: CGFloat, weight: NSFont.Weight) -> NSFont { return NSFont(size: ofSize) }
    open class func menuFont(ofSize: CGFloat) -> NSFont { return NSFont(size: ofSize) }
    open var ascender: CGFloat { return (size * 0.95).rounded() }
    open var descender: CGFloat { return -(size * 0.25).rounded() }
    open var leading: CGFloat { return 0 }
    open var pointSize: CGFloat { return size }
    open var capHeight: CGFloat { return size * 0.7 }
}

public struct NSStringDrawingOptions: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let usesLineFragmentOrigin = NSStringDrawingOptions(rawValue: 1)
    public static let usesFontLeading = NSStringDrawingOptions(rawValue: 2)
    public static let truncatesLastVisibleLine = NSStringDrawingOptions(rawValue: 32)
}
open class NSStringDrawingContext: NSObject {}

public enum NSLineBreakMode: Int { case byWordWrapping, byCharWrapping, byClipping, byTruncatingHead, byTruncatingTail, byTruncatingMiddle }
public enum NSTextAlignment: Int { case left, right, center, justified, natural }

open class NSParagraphStyle: NSObject {
    open var lineBreakMode: NSLineBreakMode { return .byWordWrapping }
    open var alignment: NSTextAlignment { return .left }
}
open class NSMutableParagraphStyle: NSParagraphStyle {
    private var lb = NSLineBreakMode.byWordWrapping, al = NSTextAlignment.left
    open override var lineBreakMode: NSLineBreakMode { get { return lb } set { lb = newValue } }
    open override var alignment: NSTextAlignment { get { return al } set { al = newValue } }
    open var lineSpacing: CGFloat = 0
}

extension NSAttributedString.Key {
    public static let font = NSAttributedString.Key("NSFont")
    public static let foregroundColor = NSAttributedString.Key("NSColor")
    public static let paragraphStyle = NSAttributedString.Key("NSParagraphStyle")
    public static let kern = NSAttributedString.Key("NSKern")
}

func shimMeasure(_ s: String, _ font: NSFont?, wrapAt: CGFloat? = nil) -> NSSize {
    let pt = font?.pointSize ?? 13
    let lineH = (pt * 0.95).rounded() + (pt * 0.25).rounded()
    let cw = pt * 0.55
    guard let maxW = wrapAt, maxW > 0 else {
        let longest = s.components(separatedBy: "\n").map { $0.count }.max() ?? 0
        return NSSize(width: CGFloat(longest) * cw, height: lineH)
    }
    var lines = 0
    for para in s.components(separatedBy: "\n") {
        var x: CGFloat = 0
        lines += 1
        for word in para.components(separatedBy: " ") where !word.isEmpty {
            let w = CGFloat(word.count + 1) * cw
            if x > 0 && x + w > maxW { lines += 1; x = 0 }
            x += w
        }
    }
    return NSSize(width: maxW, height: CGFloat(lines) * lineH)
}
extension NSAttributedString {
    var shimFont: NSFont? { return length == 0 ? nil : attribute(.font, at: 0, effectiveRange: nil) as? NSFont }
    public func draw(with rect: NSRect, options: NSStringDrawingOptions = [], context: NSStringDrawingContext?) {}
    public func draw(in rect: NSRect) {}
    public func draw(at point: NSPoint) {}
    public func boundingRect(with size: NSSize, options: NSStringDrawingOptions = [], context: NSStringDrawingContext?) -> NSRect {
        return NSRect(origin: .zero, size: shimMeasure(string, shimFont, wrapAt: size.width))
    }
    public func size() -> NSSize { return shimMeasure(string, shimFont) }
}
extension NSString {
    public func size(withAttributes attrs: [NSAttributedString.Key: Any]? = nil) -> NSSize { return shimMeasure(self as String, attrs?[.font] as? NSFont) }
    public func draw(in rect: NSRect, withAttributes attrs: [NSAttributedString.Key: Any]? = nil) {}
}

open class NSBezierPath: NSObject {
    public enum WindingRule: UInt { case nonZero, evenOdd }
    public enum LineCapStyle: UInt { case butt, round, square }
    public enum LineJoinStyle: UInt { case miter, round, bevel }
    public override init() {}
    public init(rect: NSRect) {}
    public init(roundedRect: NSRect, xRadius: CGFloat, yRadius: CGFloat) {}
    public init(ovalIn: NSRect) {}
    open var windingRule: WindingRule = .nonZero
    open var lineWidth: CGFloat = 1
    open var lineCapStyle: LineCapStyle = .butt
    open var lineJoinStyle: LineJoinStyle = .miter
    open func move(to: NSPoint) {}
    open func line(to: NSPoint) {}
    open func curve(to: NSPoint, controlPoint1: NSPoint, controlPoint2: NSPoint) {}
    open func appendArc(withCenter: NSPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {}
    open func close() {}
    open func fill() {}
    open func stroke() {}
    open func addClip() {}
    open func setClip() {}
    open func append(_ path: NSBezierPath) {}
    open func setLineDash(_ pattern: UnsafePointer<CGFloat>?, count: Int, phase: CGFloat) {}
    open var bounds: NSRect { return .zero }
    open func transform(using: AffineTransform) {}
    open class func fill(_ rect: NSRect) {}
    open class func strokeLine(from: NSPoint, to: NSPoint) {}
}

public enum NSCompositingOperation: UInt { case clear, copy, sourceOver, sourceIn, sourceOut, destinationOver, destinationIn, destinationOut }
open class NSGraphicsContext: NSObject {
    open class var current: NSGraphicsContext? { get { return nil } set {} }
    open class func saveGraphicsState() {}
    open class func restoreGraphicsState() {}
    open var shouldAntialias: Bool = true
    open var compositingOperation: NSCompositingOperation = .sourceOver
    public init(bitmapImageRep: NSBitmapImageRep) {}
}

open class NSImage: NSObject {
    public init(size: NSSize) {}
    public init?(named: String) { return nil }
    public init?(contentsOf: URL) { return nil }
    public init?(data: Data) { return nil }
    public init(size: NSSize, flipped: Bool, drawingHandler: @escaping (NSRect) -> Bool) {}
    open var size: NSSize = .zero
    open var isTemplate: Bool = false
    open func lockFocus() {}
    open func unlockFocus() {}
    open func draw(in rect: NSRect) {}
    open func tiffRepresentation(using: NSBitmapImageRep.TIFFCompression, factor: Float) -> Data? { return nil }
    open var tiffRepresentation: Data? { return nil }
    open func addRepresentation(_ rep: NSImageRep) {}
}
open class NSImageRep: NSObject {}
open class NSBitmapImageRep: NSImageRep {
    public enum TIFFCompression: UInt { case none }
    public enum FileType: UInt { case png, tiff }
    public init?(data: Data) { return nil }
    public init?(bitmapDataPlanes: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>?, pixelsWide: Int, pixelsHigh: Int, bitsPerSample: Int, samplesPerPixel: Int, hasAlpha: Bool, isPlanar: Bool, colorSpaceName: NSColorSpaceName, bytesPerRow: Int, bitsPerPixel: Int) { return nil }
    open func representation(using: FileType, properties: [NSBitmapImageRep.PropertyKey: Any]) -> Data? { return nil }
    public struct PropertyKey: Hashable { public let rawValue: String }
    open var size: NSSize = .zero
}
public struct NSColorSpaceName: Hashable { public let rawValue: String; public static let deviceRGB = NSColorSpaceName(rawValue: "NSDeviceRGBColorSpace"); public static let calibratedRGB = NSColorSpaceName(rawValue: "NSCalibratedRGBColorSpace") }

open class NSCursor: NSObject {
    public static var pointingHand: NSCursor { return NSCursor() }
    public static var arrow: NSCursor { return NSCursor() }
    public static var iBeam: NSCursor { return NSCursor() }
    open func set() {}
}

open class NSEvent: NSObject {
    public struct ModifierFlags: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let shift = ModifierFlags(rawValue: 1), control = ModifierFlags(rawValue: 2), option = ModifierFlags(rawValue: 4), command = ModifierFlags(rawValue: 8)
        public static let deviceIndependentFlagsMask = ModifierFlags(rawValue: 0xffff0000) }
    public enum EventType: UInt { case leftMouseDown, leftMouseUp, rightMouseDown, keyDown, scrollWheel, mouseMoved, leftMouseDragged }
    public struct EventTypeMask: OptionSet { public let rawValue: UInt64; public init(rawValue: UInt64) { self.rawValue = rawValue }
        public static let keyDown = EventTypeMask(rawValue: 1 << 10), leftMouseDown = EventTypeMask(rawValue: 2), mouseMoved = EventTypeMask(rawValue: 1 << 5), scrollWheel = EventTypeMask(rawValue: 1 << 22) }
    open var locationInWindow: NSPoint { return .zero }
    open var modifierFlags: ModifierFlags { return [] }
    open var keyCode: UInt16 { return 0 }
    open var characters: String? { return nil }
    open var charactersIgnoringModifiers: String? { return nil }
    open var clickCount: Int { return 1 }
    open var scrollingDeltaY: CGFloat { return 0 }
    open var scrollingDeltaX: CGFloat { return 0 }
    open var hasPreciseScrollingDeltas: Bool { return false }
    open var type: EventType { return .keyDown }
    open var window: NSWindow? { return nil }
    open class var mouseLocation: NSPoint { return .zero }
    open class var modifierFlags: ModifierFlags { return [] }
    open class func addLocalMonitorForEvents(matching: EventTypeMask, handler: @escaping (NSEvent) -> NSEvent?) -> Any? { return nil }
    open class func addGlobalMonitorForEvents(matching: EventTypeMask, handler: @escaping (NSEvent) -> Void) -> Any? { return nil }
    open class func removeMonitor(_ m: Any) {}
}

open class NSResponder: NSObject {
    open func mouseDown(with event: NSEvent) {}
    open func mouseUp(with event: NSEvent) {}
    open func mouseDragged(with event: NSEvent) {}
    open func mouseMoved(with event: NSEvent) {}
    open func mouseEntered(with event: NSEvent) {}
    open func mouseExited(with event: NSEvent) {}
    open func rightMouseDown(with event: NSEvent) {}
    open func scrollWheel(with event: NSEvent) {}
    open func keyDown(with event: NSEvent) {}
    open func flagsChanged(with event: NSEvent) {}
    open var acceptsFirstResponder: Bool { return false }
    open func becomeFirstResponder() -> Bool { return true }
    open func resignFirstResponder() -> Bool { return true }
    open func moveUp(_ sender: Any?) {}
    open func moveDown(_ sender: Any?) {}
    open func moveUpAndModifySelection(_ sender: Any?) {}
    open func moveDownAndModifySelection(_ sender: Any?) {}
    open func insertNewline(_ sender: Any?) {}
    open func cancelOperation(_ sender: Any?) {}
    open func insertTab(_ sender: Any?) {}
    open func insertBacktab(_ sender: Any?) {}
    open func deleteBackward(_ sender: Any?) {}
    open var nextResponder: NSResponder?
}

public struct NSTrackingAreaOptions: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue } }
open class NSTrackingArea: NSObject {
    public typealias Options = NSTrackingAreaOptions
    public init(rect: NSRect, options: NSTrackingArea.Options, owner: Any?, userInfo: [AnyHashable: Any]?) {}
}
extension NSTrackingAreaOptions {
    public static let mouseEnteredAndExited = NSTrackingAreaOptions(rawValue: 1), mouseMoved = NSTrackingAreaOptions(rawValue: 2)
    public static let activeAlways = NSTrackingAreaOptions(rawValue: 0x80), inVisibleRect = NSTrackingAreaOptions(rawValue: 0x200)
    public static let cursorUpdate = NSTrackingAreaOptions(rawValue: 4), activeInKeyWindow = NSTrackingAreaOptions(rawValue: 0x20)
}

public enum NSFocusRingType: UInt { case `default`, none, exterior }

open class NSView: NSResponder {
    public init(frame frameRect: NSRect) { self.frame = frameRect }
    public required init?(coder: NSCoder) { return nil }
    public convenience override init() { self.init(frame: .zero) }
    open var frame: NSRect
    open var bounds: NSRect { return NSRect(origin: .zero, size: frame.size) }
    open var isFlipped: Bool { return false }
    open var needsDisplay: Bool = false
    open var needsLayout: Bool = false
    open var isHidden: Bool = false
    open var alphaValue: CGFloat = 1
    open var toolTip: String?
    open var wantsLayer: Bool = false
    open var subviews: [NSView] = []
    open weak var superview: NSView?
    open var window: NSWindow? { return shimWindow }
    open func addSubview(_ v: NSView) { v.removeFromSuperview(); subviews.append(v); v.superview = self; v.shimWindow = shimWindow }
    open func addSubview(_ v: NSView, positioned: NSWindow.OrderingMode, relativeTo: NSView?) { addSubview(v) }
    open func removeFromSuperview() { superview?.subviews.removeAll { $0 === self }; superview = nil }
    var shimWindow: NSWindow? { didSet { for v in subviews { v.shimWindow = shimWindow } } }
    open func draw(_ dirtyRect: NSRect) {}
    open func layout() {}
    open func setFrameSize(_ newSize: NSSize) { frame.size = newSize }
    open func setFrameOrigin(_ p: NSPoint) { frame.origin = p }
    open func convert(_ point: NSPoint, from view: NSView?) -> NSPoint { return point }
    open func convert(_ point: NSPoint, to view: NSView?) -> NSPoint { return point }
    open func convert(_ rect: NSRect, to view: NSView?) -> NSRect { return rect }
    open func hitTest(_ point: NSPoint) -> NSView? { return nil }
    open func acceptsFirstMouse(for event: NSEvent?) -> Bool { return false }
    open func updateTrackingAreas() {}
    open func addTrackingArea(_ a: NSTrackingArea) {}
    open func removeTrackingArea(_ a: NSTrackingArea) {}
    open func resetCursorRects() {}
    open func addCursorRect(_ r: NSRect, cursor: NSCursor) {}
    open func discardCursorRects() {}
    open func setNeedsDisplay(_ r: NSRect) {}
    open func display() {}
    open func scroll(_ p: NSPoint) {}
    open func scrollToVisible(_ r: NSRect) -> Bool { return false }
    open var enclosingScrollView: NSScrollView? { return nil }
    open var visibleRect: NSRect { return bounds }
    open func viewDidMoveToWindow() {}
    open func bitmapImageRepForCachingDisplay(in rect: NSRect) -> NSBitmapImageRep? { return nil }
    open func cacheDisplay(in rect: NSRect, to rep: NSBitmapImageRep) {}
    open var focusRingType: NSFocusRingType = .default
}

open class NSClipView: NSView {
    open var documentView: NSView?
    open override var bounds: NSRect { get { return .zero } set {} }
    open var drawsBackground: Bool = true
    open func scroll(to: NSPoint) {}
}
open class NSScroller: NSView { public enum KnobStyle: Int { case `default`, dark, light }; public enum Style: Int { case legacy, overlay } }
open class NSScrollView: NSView {
    open var documentView: NSView?
    open var hasVerticalScroller: Bool = false
    open var hasHorizontalScroller: Bool = false
    open var drawsBackground: Bool = true
    open var backgroundColor: NSColor = .white
    open var autohidesScrollers: Bool = false
    open var scrollerStyle: NSScroller.Style = .overlay
    open var scrollerKnobStyle: NSScroller.KnobStyle = .default
    open var contentView: NSClipView = NSClipView(frame: .zero)
    open var documentVisibleRect: NSRect { return .zero }
    open var verticalScrollElasticity: ElasticityMode = .automatic
    public enum ElasticityMode: Int { case automatic, none, allowed }
    open func reflectScrolledClipView(_ v: NSClipView) {}
}

open class NSText: NSView {
    open func selectAll(_ sender: Any?) {}
    open var string: String = ""
    open func selectedRange() -> NSRange { return NSRange(location: 0, length: 0) }
}
open class NSTextView: NSText {
    open var insertionPointColor: NSColor = .black
    open func setSelectedRange(_ r: NSRange) {}
}

open class NSCell: NSObject {
    open var isScrollable: Bool = false
    open var wraps: Bool = false
    open var lineBreakMode: NSLineBreakMode = .byTruncatingTail
    open var usesSingleLineMode: Bool = true
}

public protocol NSControlTextEditingDelegate: AnyObject {
}
public protocol NSTextFieldDelegate: NSControlTextEditingDelegate {
}

open class NSControl: NSView {
    open var stringValue: String = ""
    open var font: NSFont?
    open var alignment: NSTextAlignment = .natural
    open var isEnabled: Bool = true
    open var cell: NSCell? = NSCell()
    open var target: AnyObject?
    open var action: Selector?
    open var usesSingleLineMode: Bool = true
    open func currentEditor() -> NSText? { return nil }
}

open class NSTextField: NSControl {
    open var isBordered: Bool = true
    open var isBezeled: Bool = true
    open var drawsBackground: Bool = true
    open var isEditable: Bool = true
    open var isSelectable: Bool = true
    open var textColor: NSColor?
    open var backgroundColor: NSColor?
    open var placeholderString: String?
    open var placeholderAttributedString: NSAttributedString?
    open weak var delegate: NSTextFieldDelegate?
    open var maximumNumberOfLines: Int = 1
    open func selectText(_ sender: Any?) {}
}

open class NSMenuItem: NSObject {
    public init(title: String, action: Selector?, keyEquivalent: String) {}
    open class func separator() -> NSMenuItem { return NSMenuItem(title: "", action: nil, keyEquivalent: "") }
    open var title: String = ""
    open var target: AnyObject?
    open var action: Selector?
    open var isEnabled: Bool = true
    open var isHidden: Bool = false
    open var state: NSControl.StateValue = .off
    open var submenu: NSMenu?
    open var representedObject: Any?
    open var keyEquivalentModifierMask: NSEvent.ModifierFlags = []
    open var attributedTitle: NSAttributedString?
    open var toolTip: String?
    open var tag: Int = 0
}
extension NSControl { public struct StateValue: Equatable { public let rawValue: Int; public static let on = StateValue(rawValue: 1), off = StateValue(rawValue: 0) } }

public protocol NSMenuDelegate: AnyObject {
}
open class NSMenu: NSObject {
    public init(title: String) {}
    public override init() {}
    open func addItem(_ item: NSMenuItem) {}
    @discardableResult open func addItem(withTitle: String, action: Selector?, keyEquivalent: String) -> NSMenuItem { return NSMenuItem(title: withTitle, action: action, keyEquivalent: keyEquivalent) }
    open func removeAllItems() {}
    open var items: [NSMenuItem] = []
    open weak var delegate: NSMenuDelegate?
    open var autoenablesItems: Bool = true
    open func popUp(positioning item: NSMenuItem?, at location: NSPoint, in view: NSView?) -> Bool { return true }
    open var appearance: NSAppearance?
    open var font: NSFont?
}

open class NSStatusBarButton: NSControl {
    open var image: NSImage?
    open var title: String = ""
    open var imagePosition: NSControl.ImagePosition = .imageLeft
    open var attributedTitle: NSAttributedString = NSAttributedString(string: "")
    open func sendAction(on mask: NSEvent.EventTypeMask) -> Int { return 0 }
}
extension NSControl { public enum ImagePosition: UInt { case noImage, imageOnly, imageLeft, imageRight } }
open class NSStatusItem: NSObject {
    open var button: NSStatusBarButton? { return NSStatusBarButton(frame: .zero) }
    open var menu: NSMenu?
    open var length: CGFloat = 0
    open var isVisible: Bool = true
}
open class NSStatusBar: NSObject {
    open class var system: NSStatusBar { return NSStatusBar() }
    open func statusItem(withLength: CGFloat) -> NSStatusItem { return NSStatusItem() }
    open func removeStatusItem(_ i: NSStatusItem) {}
    open var thickness: CGFloat { return 22 }
}
extension NSStatusItem {
    public static let variableLength: CGFloat = -1
    public static let squareLength: CGFloat = -2
}

open class NSAppearance: NSObject {
    public struct Name: Hashable { public let rawValue: String; public static let darkAqua = Name(rawValue: "d"), aqua = Name(rawValue: "a"), vibrantDark = Name(rawValue: "vd") }
    public init?(named: NSAppearance.Name) {}
}

open class NSScreen: NSObject {
    open class var screens: [NSScreen] { return [NSScreen()] }
    open class var main: NSScreen? { return NSScreen() }
    open var frame: NSRect { return NSRect(x: 0, y: 0, width: 1440, height: 900) }
    open var visibleFrame: NSRect { return NSRect(x: 0, y: 0, width: 1440, height: 875) }
    open var backingScaleFactor: CGFloat { return 2 }
}

public protocol NSWindowDelegate: AnyObject {
}

open class NSWindow: NSResponder {
    public struct StyleMask: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let borderless = StyleMask([]), titled = StyleMask(rawValue: 1), closable = StyleMask(rawValue: 2), miniaturizable = StyleMask(rawValue: 4)
        public static let resizable = StyleMask(rawValue: 8), nonactivatingPanel = StyleMask(rawValue: 128), fullSizeContentView = StyleMask(rawValue: 1 << 15), utilityWindow = StyleMask(rawValue: 16) }
    public enum BackingStoreType: UInt { case retained, nonretained, buffered }
    public enum OrderingMode: Int { case below = -1, out = 0, above = 1 }
    public struct Level: Hashable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
        public static let normal = Level(rawValue: 0), floating = Level(rawValue: 3), statusBar = Level(rawValue: 25), modalPanel = Level(rawValue: 8), popUpMenu = Level(rawValue: 101) }
    public struct CollectionBehavior: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let canJoinAllSpaces = CollectionBehavior(rawValue: 1), moveToActiveSpace = CollectionBehavior(rawValue: 2), fullScreenAuxiliary = CollectionBehavior(rawValue: 256), stationary = CollectionBehavior(rawValue: 16), ignoresCycle = CollectionBehavior(rawValue: 64), transient = CollectionBehavior(rawValue: 8) }
    public enum TitleVisibility: Int { case visible, hidden }
    static var shimAll: [NSWindow] = []
    private var shimFrame = NSRect.zero
    private var shimVisible = false
    public init(contentRect: NSRect, styleMask: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        shimFrame = contentRect
        super.init()
        NSWindow.shimAll.append(self)
    }
    open var title: String = ""
    open var contentView: NSView? { didSet { contentView?.frame = NSRect(origin: .zero, size: shimFrame.size); contentView?.shimWindow = self } }
    open var frame: NSRect { return shimFrame }
    open var isReleasedWhenClosed: Bool = true
    open var appearance: NSAppearance?
    open var backgroundColor: NSColor = .white
    open var level: Level = .normal
    open var collectionBehavior: CollectionBehavior = []
    open var isOpaque: Bool = true
    open var hasShadow: Bool = true
    open var isVisible: Bool { return shimVisible }
    open var isKeyWindow: Bool { return false }
    open var isMovableByWindowBackground: Bool = false
    open var hidesOnDeactivate: Bool = false
    open var titlebarAppearsTransparent: Bool = false
    open var titleVisibility: TitleVisibility = .visible
    open var styleMask: StyleMask = []
    open weak var delegate: NSWindowDelegate?
    open var firstResponder: NSResponder? { return nil }
    open var screen: NSScreen? { return nil }
    open var canBecomeKey: Bool { return true }
    open var canBecomeMain: Bool { return true }
    open var initialFirstResponder: NSView?
    open var autorecalculatesKeyViewLoop: Bool = false
    open var animationBehavior: AnimationBehavior = .default
    public enum AnimationBehavior: Int { case `default`, none, documentWindow, utilityWindow, alertPanel }
    open func close() { shimVisible = false; NSWindow.shimAll.removeAll { $0 === self } }
    open func orderOut(_ sender: Any?) { shimVisible = false }
    open func orderFront(_ sender: Any?) { shimVisible = true }
    open func orderFrontRegardless() { shimVisible = true }
    open func makeKeyAndOrderFront(_ sender: Any?) { shimVisible = true }
    open func makeKey() {}
    open func center() {}
    open func setFrame(_ r: NSRect, display: Bool) { shimFrame = r; contentView?.setFrameSize(r.size) }
    open func setFrame(_ r: NSRect, display: Bool, animate: Bool) { setFrame(r, display: display) }
    open func setFrameOrigin(_ p: NSPoint) { shimFrame.origin = p }
    open func setFrameTopLeftPoint(_ p: NSPoint) { shimFrame.origin = NSPoint(x: p.x, y: p.y - shimFrame.height) }
    open func setContentSize(_ s: NSSize) { shimFrame.size = s; contentView?.setFrameSize(s) }
    open func makeFirstResponder(_ r: NSResponder?) -> Bool { return true }
    open func frameRect(forContentRect r: NSRect) -> NSRect { return r }
    open func contentRect(forFrameRect r: NSRect) -> NSRect { return r }
    open func performClose(_ sender: Any?) {}
    open func miniaturize(_ sender: Any?) {}
    open var isMiniaturized: Bool { return false }
    open func deminiaturize(_ sender: Any?) {}
    open func invalidateCursorRects(for v: NSView) {}
    open func sendEvent(_ e: NSEvent) {}
}
open class NSPanel: NSWindow {
    open var isFloatingPanel: Bool = false
    open var becomesKeyOnlyIfNeeded: Bool = false
    open var worksWhenModal: Bool = false
}

public protocol NSApplicationDelegate: AnyObject {
}
open class NSApplication: NSResponder {
    public enum ActivationPolicy: Int { case regular, accessory, prohibited }
    public struct ModalResponse: Equatable { public let rawValue: Int; public static let OK = ModalResponse(rawValue: 1), cancel = ModalResponse(rawValue: 0), stop = ModalResponse(rawValue: -1000) }
    open class var shared: NSApplication { return NSApplication() }
    open weak var delegate: NSApplicationDelegate?
    open func setActivationPolicy(_ p: ActivationPolicy) -> Bool { return true }
    open func activate(ignoringOtherApps: Bool) {}
    open func run() {}
    open func terminate(_ sender: Any?) {}
    open func runModal(for w: NSWindow) -> ModalResponse { return .OK }
    open func stopModal() {}
    open func stopModal(withCode: ModalResponse) {}
    open var isActive: Bool { return false }
    open var windows: [NSWindow] { return NSWindow.shimAll }
    open var keyWindow: NSWindow? { return nil }
    open var modalWindow: NSWindow? { return nil }
    open var appearance: NSAppearance?
    open var applicationIconImage: NSImage?
    open func orderFrontStandardAboutPanel(_ sender: Any?) {}
    open var mainMenu: NSMenu?
    open func hide(_ sender: Any?) {}
}
public var NSApp: NSApplication! = NSApplication.shared

open class NSRunningApplication: NSObject {
    open var localizedName: String? { return nil }
    open var bundleIdentifier: String? { return nil }
    open var processIdentifier: Int32 { return 0 }
    open var executableURL: URL? { return nil }
    open var bundleURL: URL? { return nil }
    open class var current: NSRunningApplication { return NSRunningApplication() }
    open class func runningApplications(withBundleIdentifier: String) -> [NSRunningApplication] { return [] }
    open func terminate() -> Bool { return true }
    open func activate(options: ActivationOptions = []) -> Bool { return true }
    public struct ActivationOptions: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let activateIgnoringOtherApps = ActivationOptions(rawValue: 2) }
}
open class NSWorkspace: NSObject {
    open class var shared: NSWorkspace { return NSWorkspace() }
    open var frontmostApplication: NSRunningApplication? { return nil }
    open var notificationCenter: NotificationCenter { return NotificationCenter.default }
    open func open(_ url: URL) -> Bool { return true }
    open func activateFileViewerSelecting(_ urls: [URL]) {}
    public static let didWakeNotification = Notification.Name("NSWorkspaceDidWakeNotification")
    public static let willSleepNotification = Notification.Name("NSWorkspaceWillSleepNotification")
    public static let screensDidSleepNotification = Notification.Name("NSWorkspaceScreensDidSleepNotification")
    public static let screensDidWakeNotification = Notification.Name("NSWorkspaceScreensDidWakeNotification")
    public static let sessionDidResignActiveNotification = Notification.Name("NSWorkspaceSessionDidResignActiveNotification")
    public static let sessionDidBecomeActiveNotification = Notification.Name("NSWorkspaceSessionDidBecomeActiveNotification")
    public static let didActivateApplicationNotification = Notification.Name("NSWorkspaceDidActivateApplicationNotification")
}

open class NSPasteboard: NSObject {
    public struct PasteboardType: Hashable { public let rawValue: String; public init(_ s: String) { rawValue = s }; public static let string = PasteboardType("public.utf8-plain-text") }
    open class var general: NSPasteboard { return NSPasteboard() }
    open func clearContents() -> Int { return 0 }
    open func setString(_ s: String, forType: PasteboardType) -> Bool { return true }
    open func string(forType: PasteboardType) -> String? { return nil }
}

open class NSSound: NSObject {
    public init?(data: Data) {}
    public init?(contentsOf url: URL, byReference: Bool) {}
    open var volume: Float = 1
    open func play() -> Bool { return true }
    open func stop() -> Bool { return true }
    open var isPlaying: Bool { return false }
}

open class NSAlert: NSObject {
    open var messageText: String = ""
    open var informativeText: String = ""
    open func addButton(withTitle: String) -> NSButton { return NSButton(frame: .zero) }
    open func runModal() -> NSApplication.ModalResponse { return .OK }
}
open class NSButton: NSControl {}
extension NSApplication.ModalResponse { public static let alertFirstButtonReturn = NSApplication.ModalResponse(rawValue: 1000) }

open class NSHapticFeedbackManager {}

#endif
