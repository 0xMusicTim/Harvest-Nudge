// Linux smoke test of the Mac UI code: runs SelfTest against the AppKit stand-in, so every window, check-in,
// theme and language is built, laid out and painted (no pixels). Catches crashes in layout and paint code.
//   uismoke <data folder> <pictures folder>
import Foundation
let args = CommandLine.arguments
let dir = URL(fileURLWithPath: args[1], isDirectory: true)
Log.dir = dir
let store = Store(dir: dir)
store.load()
L.set(store.data.settings.language)
Theme.apply(store.data.settings.theme)
let app = App(store: store, args: ["--test", "--no-sound"])
DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { SelfTest.start(app, out: URL(fileURLWithPath: args[2], isDirectory: true)) }
RunLoop.main.run()
