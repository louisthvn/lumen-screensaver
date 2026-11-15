import AppKit

// Command-line layout verification:
//   Lumen --snapshot-settings <path.png> [--tab N]
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot-settings"), i + 1 < args.count {
    let path = args[i + 1]
    var tab = 0
    if let t = args.firstIndex(of: "--tab"), t + 1 < args.count { tab = Int(args[t + 1]) ?? 0 }
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let suite = "com.lumen.snapshot"
    let defaults = UserDefaults(suiteName: suite) ?? .standard
    defaults.removePersistentDomain(forName: suite)
    let controller = SettingsWindowController(settings: Settings(defaults: defaults), asSheet: false)
    controller.selectTab(tab)
    guard let view = controller.window.contentView else { exit(1) }
    view.frame = NSRect(x: 0, y: 0, width: 860, height: 600)
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
    view.cacheDisplay(in: view.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
    do { try png.write(to: URL(fileURLWithPath: path)) } catch { FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1) }
    defaults.removePersistentDomain(forName: suite)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
