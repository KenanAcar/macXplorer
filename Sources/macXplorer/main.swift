import AppKit

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--export-iconset"), i + 1 < args.count {
    do { try AppIcon.exportIconset(to: args[i + 1]); exit(0) } catch { print(error); exit(1) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
