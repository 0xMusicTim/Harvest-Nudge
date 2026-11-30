#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// Starts Harvest Nudge: finds the data folder, loads it, sets language and look, and runs the menu-bar app.
///   --data <folder>   use another data folder (handy for testing; same layout as on Windows)
///   --updated         just updated itself: say what's new
///   --selftest <dir>  open every window, save pictures of them into <dir>, quit (see SelfTest.swift)
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let args: [String]
    private(set) var app: App?

    init(args: [String]) { self.args = args }

    static func dataDir(_ args: [String]) -> URL {
        if let i = args.firstIndex(of: "--data"), i + 1 < args.count {
            return URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Harvest Nudge", isDirectory: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let dir = AppDelegate.dataDir(args)
        Log.dir = dir
        let store = Store(dir: dir)
        store.load()
        L.set(store.data.settings.language)
        Theme.apply(store.data.settings.theme)
        let a = App(store: store, args: args)
        app = a
        Platform.installMainMenu { [weak a] in a?.quit() }
        Platform.listenForOtherCopies { [weak a] in a?.showMain() }
        if let i = args.firstIndex(of: "--selftest"), i + 1 < args.count {
            let out = URL(fileURLWithPath: args[i + 1], isDirectory: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { SelfTest.start(a, out: out) }
        }
    }

    /// Opening the app again (Finder, Spotlight, Dock) shows the week.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        app?.showMain()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) { app?.shutdown() }
}

let arguments = CommandLine.arguments
if !arguments.contains("--selftest") && Platform.signalRunningCopy() {
    exit(0)       // the copy that's already running shows its week instead
}
let nsApp = NSApplication.shared
let delegate = AppDelegate(args: arguments)
nsApp.delegate = delegate
_ = nsApp.setActivationPolicy(.accessory)
nsApp.run()
