import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settings = Settings(defaults: .standard)
    private var window: NSWindow!
    private var root: PreviewRootView!
    private var lumen: LumenView!
    private var settingsController: SettingsWindowController?
    private var isFullScreen = false

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        buildMenu()

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 680),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Lumen"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .black
        window.minSize = NSSize(width: 720, height: 460)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.delegate = self
        window.isReleasedWhenClosed = false

        lumen = LumenView(frame: NSRect(x: 0, y: 0, width: 1100, height: 680), settings: settings)
        root = PreviewRootView(lumen: lumen, settings: settings)
        root.onSettings = { [weak self] in self?.openSettings(nil) }
        root.onFullScreen = { [weak self] in self?.toggleFullScreen(nil) }
        root.onInstall = { [weak self] in self?.installSaver(nil) }
        root.onNext = { [weak self] in self?.nextScene(nil) }
        root.onPrevious = { [weak self] in self?.previousScene(nil) }
        root.onClock = { [weak self] in self?.nextClockFace(nil) }
        root.onEscape = { [weak self] in
            if self?.isFullScreen == true { self?.toggleFullScreen(nil) }
        }
        window.contentView = root
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(root)
        lumen.start()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === window { lumen.stop() }
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        isFullScreen = true
        root.setFullScreen(true)
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        isFullScreen = false
        root.setFullScreen(false)
    }

    // MARK: Actions

    @objc func nextScene(_ sender: Any?) { lumen.advance(by: 1); persistScene() }
    @objc func previousScene(_ sender: Any?) { lumen.advance(by: -1); persistScene() }

    private func persistScene() {
        if let id = lumen.currentScene?.id, id != settings.sceneID { settings.sceneID = id }
    }

    @objc func nextClockFace(_ sender: Any?) {
        let ids = ClockRegistry.all.map { $0.id } + ["none"]
        let i = ids.firstIndex(of: settings.clockFaceID) ?? -1
        settings.clockFaceID = ids[(i + 1) % ids.count]
        root.flash(settings.clockFaceID == "none" ? "No clock"
                   : (ClockRegistry.all.first { $0.id == settings.clockFaceID }?.name ?? ""))
    }

    @objc func toggleFullScreen(_ sender: Any?) { window.toggleFullScreen(nil) }

    @objc func openSettings(_ sender: Any?) {
        if settingsController == nil {
            settingsController = SettingsWindowController(settings: settings, asSheet: false)
        }
        guard let w = settingsController?.window else { return }
        if !w.isVisible { w.center() }
        w.makeKeyAndOrderFront(nil)
    }

    @objc func installSaver(_ sender: Any?) {
        let url = Bundle.main.resourceURL?.appendingPathComponent("Lumen.saver")
        if let url, FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.open(url)
        } else {
            let a = NSAlert()
            a.messageText = "The screen saver isn't bundled with this app"
            a.informativeText = "Lumen.saver was not found inside the app. Rebuild with build.sh, or install it from the build folder."
            a.alertStyle = .warning
            a.runModal()
        }
    }

    // MARK: Menu

    private func buildMenu() {
        let main = NSMenu()
        func item(_ title: String, _ sel: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            i.keyEquivalentModifierMask = key.isEmpty ? [] : mods
            return i
        }
        func own(_ i: NSMenuItem) -> NSMenuItem { i.target = self; return i }
        func add(_ title: String, _ build: (NSMenu) -> Void) -> NSMenu {
            let m = NSMenu(title: title)
            build(m)
            let host = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            host.submenu = m
            main.addItem(host)
            return m
        }

        _ = add("Lumen") { m in
            m.addItem(item("About Lumen", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
            m.addItem(.separator())
            m.addItem(own(item("Settings…", #selector(openSettings(_:)), ",")))
            m.addItem(own(item("Install Screen Saver…", #selector(installSaver(_:)))))
            m.addItem(.separator())
            m.addItem(item("Hide Lumen", #selector(NSApplication.hide(_:)), "h"))
            m.addItem(item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
            m.addItem(item("Show All", #selector(NSApplication.unhideAllApplications(_:))))
            m.addItem(.separator())
            m.addItem(item("Quit Lumen", #selector(NSApplication.terminate(_:)), "q"))
        }
        _ = add("Edit") { m in
            m.addItem(item("Undo", Selector(("undo:")), "z"))
            m.addItem(item("Redo", Selector(("redo:")), "z", [.command, .shift]))
            m.addItem(.separator())
            m.addItem(item("Cut", #selector(NSText.cut(_:)), "x"))
            m.addItem(item("Copy", #selector(NSText.copy(_:)), "c"))
            m.addItem(item("Paste", #selector(NSText.paste(_:)), "v"))
            m.addItem(item("Select All", #selector(NSText.selectAll(_:)), "a"))
        }
        _ = add("View") { m in
            let right = String(UnicodeScalar(NSRightArrowFunctionKey)!)
            let left = String(UnicodeScalar(NSLeftArrowFunctionKey)!)
            m.addItem(own(item("Next Scene", #selector(nextScene(_:)), right, [])))
            m.addItem(own(item("Previous Scene", #selector(previousScene(_:)), left, [])))
            m.addItem(own(item("Next Clock Face", #selector(nextClockFace(_:)), "c", [])))
            m.addItem(.separator())
            m.addItem(own(item("Toggle Full Screen", #selector(toggleFullScreen(_:)), "f", [.command])))
            let alt = item("Toggle Full Screen", #selector(toggleFullScreen(_:)), "f", [.control, .command])
            alt.target = self
            alt.isAlternate = true
            m.addItem(alt)
        }
        let windowMenu = add("Window") { m in
            m.addItem(item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
            m.addItem(item("Zoom", #selector(NSWindow.performZoom(_:))))
            m.addItem(.separator())
            m.addItem(item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))))
        }
        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }
}
