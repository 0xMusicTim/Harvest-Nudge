// The few places that talk to macOS directly: global hotkey (Carbon), idle time (CoreGraphics),
// the app in front and its window title (Accessibility), open at login (ServiceManagement),
// selectors for menus and text-field commands. The #else half lets the rest be type-checked on Linux.
import Foundation

#if canImport(AppKit)
import AppKit
import Carbon.HIToolbox
import ApplicationServices
import ServiceManagement

enum Platform {
    static let isMac = true

    /// Text-field commands the app handles itself.
    static func editCommand(_ sel: Selector) -> String? {
        switch sel {
        case #selector(NSResponder.moveUp(_:)): return "up"
        case #selector(NSResponder.moveDown(_:)): return "down"
        case #selector(NSResponder.moveUpAndModifySelection(_:)): return "shift-up"
        case #selector(NSResponder.moveDownAndModifySelection(_:)): return "shift-down"
        case #selector(NSResponder.insertNewline(_:)): return "enter"
        case #selector(NSResponder.cancelOperation(_:)): return "esc"
        case #selector(NSResponder.insertTab(_:)): return "tab"
        case #selector(NSResponder.insertBacktab(_:)): return "backtab"
        default: return nil
        }
    }

    private final class MenuAction: NSObject {
        let fn: () -> Void
        init(_ fn: @escaping () -> Void) { self.fn = fn }
        @objc func fire(_ sender: Any?) { fn() }
    }

    /// A menu item that runs a closure.
    static func menuItem(_ title: String, key: String = "", _ fn: @escaping () -> Void) -> NSMenuItem {
        let a = MenuAction(fn)
        let item = NSMenuItem(title: title, action: #selector(MenuAction.fire(_:)), keyEquivalent: key)
        item.target = a
        item.representedObject = a      // menu items hold their target weakly
        return item
    }

    /// Seconds since the last keyboard / mouse / trackpad input anywhere.
    static func idleSeconds() -> Double {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    /// The app in front, and (with Accessibility allowed) its window title. Nil while Harvest Nudge itself is in front.
    static func foreground(titles: Bool) -> Foreground? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier { return nil }
        let name = app.localizedName ?? app.bundleIdentifier ?? "?"
        let proc = app.executableURL?.lastPathComponent ?? name
        var title = ""
        if titles && AXIsProcessTrusted() {
            let ax = AXUIElementCreateApplication(app.processIdentifier)
            var win: CFTypeRef?
            if AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &win) == .success, let w = win {
                var t: CFTypeRef?
                if AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &t) == .success, let s = t as? String {
                    title = s
                }
            }
        }
        return Foreground(proc: proc, label: name, title: title)
    }

    static var accessibilityAllowed: Bool { return AXIsProcessTrusted() }

    /// Shows the system prompt (once) and opens Privacy & Security → Accessibility.
    static func askAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            _ = NSWorkspace.shared.open(url)
        }
    }

    // MARK: global hotkey ⌃⌥H

    static let hotkeyName = "⌃⌥H"
    private static var hotkeyRef: EventHotKeyRef?
    private static var handlerRef: EventHandlerRef?
    private static var hotkeyAction: (() -> Void)?

    /// Registers Control+Option+H. False when another app already has it.
    static func registerHotkey(_ action: @escaping () -> Void) -> Bool {
        hotkeyAction = action
        if handlerRef == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { (_, _, _) -> OSStatus in
                DispatchQueue.main.async { Platform.hotkeyAction?() }
                return OSStatus(noErr)
            }, 1, &spec, nil, &handlerRef)
            if status != OSStatus(noErr) { return false }
        }
        if hotkeyRef != nil { return true }
        let id = EventHotKeyID(signature: OSType(0x484E5544), id: 1)    // 'HNUD'
        var ref: EventHotKeyRef?
        let st = RegisterEventHotKey(UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
        if st != OSStatus(noErr) || ref == nil { return false }
        hotkeyRef = ref
        return true
    }

    // MARK: open at login

    static func setOpenAtLogin(_ on: Bool) {
        if #available(macOS 13.0, *) {
            let svc = SMAppService.mainApp
            do {
                if on && svc.status != .enabled { try svc.register() }
                if !on && svc.status == .enabled { try svc.unregister() }
            } catch { Log.error("login item", error) }
        }
    }

    // MARK: app menu

    /// The menu bar stays hidden (menu-bar app), but its key equivalents still work while a window is in front:
    /// ⌘C ⌘V ⌘X ⌘A ⌘Z in text fields, ⌘W to close a window, ⌘Q to quit.
    static func installMainMenu(quit: @escaping () -> Void) {
        let main = NSMenu()
        let appItem = NSMenuItem(title: "Harvest Nudge", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "Harvest Nudge")
        appMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        appMenu.addItem(menuItem("Quit Harvest Nudge", key: "q", quit))
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(NSMenuItem.separator())
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    // MARK: one copy at a time

    private static let showNote = Notification.Name("agency.mom.harvestnudge.show")

    /// If Harvest Nudge is already running, asks it to show its week and returns true (this copy then quits).
    static func signalRunningCopy() -> Bool {
        let me = ProcessInfo.processInfo.processIdentifier
        let id = Bundle.main.bundleIdentifier ?? "agency.mom.harvestnudge"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.processIdentifier != me && !$0.isTerminated }
        if others.isEmpty { return false }
        DistributedNotificationCenter.default().postNotificationName(showNote, object: nil, userInfo: nil, deliverImmediately: true)
        return true
    }

    /// Runs fn when another copy was started (it quits straight away).
    static func listenForOtherCopies(_ fn: @escaping () -> Void) {
        _ = DistributedNotificationCenter.default().addObserver(forName: showNote, object: nil, queue: .main) { _ in fn() }
    }
}

#else

enum Platform {
    static let isMac = false
    static func editCommand(_ sel: Selector) -> String? { return nil }
    static func menuItem(_ title: String, key: String = "", _ fn: @escaping () -> Void) -> NSMenuItem {
        return NSMenuItem(title: title, action: nil, keyEquivalent: key)
    }
    static func idleSeconds() -> Double { return 0 }
    static func foreground(titles: Bool) -> Foreground? { return nil }
    static var accessibilityAllowed: Bool { return false }
    static func askAccessibility() {}
    static let hotkeyName = "⌃⌥H"
    static func registerHotkey(_ action: @escaping () -> Void) -> Bool { return false }
    static func setOpenAtLogin(_ on: Bool) {}
    static func installMainMenu(quit: @escaping () -> Void) {}
    static func signalRunningCopy() -> Bool { return false }
    static func listenForOtherCopies(_ fn: @escaping () -> Void) {}
}

#endif

/// error.log in the data folder.
enum Log {
    static var dir: URL?
    static func error(_ what: String, _ err: Error? = nil) {
        guard let d = dir else { return }
        let line = T.iso(Date()) + "  " + what + (err.map { ": \($0)" } ?? "") + "\n"
        let url = d.appendingPathComponent("error.log")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile()
        } else { try? line.data(using: .utf8)!.write(to: url) }
    }
}
