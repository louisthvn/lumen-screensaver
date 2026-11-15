import AppKit
import SwiftUI

final class BarModel: ObservableObject {
    @Published var title = ""
    @Published var visible = true
}

struct ControlBar: View {
    @ObservedObject var model: BarModel
    let act: (String) -> Void

    private func icon(_ name: String, _ id: String, help: String) -> some View {
        Button { act(id) } label: {
            Image(systemName: name).font(.system(size: 14, weight: .semibold)).frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help(help)
    }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                icon("chevron.left", "prev", help: "Previous theme (←)")
                Text(model.title)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(minWidth: 96)
                    .padding(.horizontal, 16).frame(height: 34)
                    .glassEffect(.regular, in: .capsule)
                icon("chevron.right", "next", help: "Next theme (→)")
                icon("paintpalette", "colorway", help: "Next colourway (C)")
                icon("textformat.123", "style", help: "Next clock style (S)")
                icon("slider.horizontal.3", "settings", help: "Settings (⌘,)")
                icon("arrow.up.left.and.arrow.down.right", "fullscreen", help: "Full screen (F)")
                Button { act("install") } label: {
                    Label("Install Screen Saver", systemImage: "arrow.down.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 16).frame(height: 34)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .opacity(model.visible ? 1 : 0)
        .animation(.easeInOut(duration: 0.35), value: model.visible)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let settings = Settings(defaults: .standard)
    var window: NSWindow!
    var lumen: LumenView!
    let bar = BarModel()
    var settingsController: SettingsWindowController?
    var hideTimer: Timer?
    var cursorHidden = false

    func applicationDidFinishLaunching(_ n: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 738),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Lumen"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .black
        window.collectionBehavior = [.fullScreenPrimary]
        window.acceptsMouseMovedEvents = true
        window.delegate = self

        let root = NSView(frame: window.contentLayoutRect)
        lumen = LumenView(frame: root.bounds, settings: settings)
        lumen.autoresizingMask = [.width, .height]
        lumen.onThemeChange = { [weak self] t in self?.bar.title = t.name }
        root.addSubview(lumen)
        let host = NSHostingView(rootView: ControlBar(model: bar, act: { [weak self] in self?.perform($0) }))
        host.sizingOptions = []
        host.frame = root.bounds
        host.autoresizingMask = [.width, .height]
        root.addSubview(host)
        window.contentView = root
        bar.title = lumen.currentTheme?.name ?? ""

        buildMenu()
        NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) { [weak self] e in self?.poke(); return e }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.window === self.window, !e.modifierFlags.contains(.command) else { return e }
            switch e.keyCode {
            case 123: self.perform("prev"); return nil
            case 124: self.perform("next"); return nil
            case 53: if self.window.styleMask.contains(.fullScreen) { self.perform("fullscreen"); return nil }
            default: break
            }
            switch e.charactersIgnoringModifiers?.lowercased() {
            case "c": self.perform("colorway"); return nil
            case "s": self.perform("style"); return nil
            case "f": self.perform("fullscreen"); return nil
            default: return e
            }
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        lumen.start()
        NSApp.activate(ignoringOtherApps: true)
        poke()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === window { NSApp.terminate(nil) }
    }

    private func poke() {
        bar.visible = true
        if cursorHidden { NSCursor.unhide(); cursorHidden = false }
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.bar.visible = false
            if self.window.styleMask.contains(.fullScreen), self.window.isKeyWindow, !self.cursorHidden {
                NSCursor.hide(); self.cursorHidden = true
            }
        }
    }

    func perform(_ id: String) {
        switch id {
        case "prev": lumen.advance(by: -1); persist()
        case "next": lumen.advance(by: 1); persist()
        case "colorway":
            guard let t = lumen.currentTheme, let n = t.artwork?.colorways.count, n > 1 else { return }
            settings.setColorway((settings.colorway(for: t.id) + 1) % n, for: t.id)
        case "style":
            guard let t = lumen.currentTheme else { return }
            let all = Theme.Layout.allCases
            let cur = settings.layout(for: t)
            let next = all[((all.firstIndex(of: cur) ?? 0) + 1) % all.count]
            settings.setLayoutOverride(next == t.layout ? nil : next, for: t.id)
        case "settings":
            if settingsController == nil { settingsController = SettingsWindowController(settings: settings, asSheet: false) }
            settingsController?.show()
        case "fullscreen": window.toggleFullScreen(nil)
        case "install":
            guard let url = Bundle.main.resourceURL?.appendingPathComponent("Lumen.saver"),
                  FileManager.default.fileExists(atPath: url.path) else {
                let a = NSAlert()
                a.messageText = "Screen saver not found"
                a.informativeText = "Lumen.saver is missing from the app bundle. Rebuild with ./build.sh."
                a.runModal()
                return
            }
            NSWorkspace.shared.open(url)
        default: break
        }
    }

    private func persist() {
        if let id = lumen.currentTheme?.id, id != settings.themeID { settings.themeID = id }
    }

    @objc func menuAction(_ sender: NSMenuItem) { if let id = sender.representedObject as? String { perform(id) } }

    private func buildMenu() {
        let main = NSMenu()
        func item(_ title: String, _ id: String, _ key: String, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: #selector(menuAction(_:)), keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            i.representedObject = id
            i.target = self
            return i
        }
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "About Lumen", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Settings…", "settings", ","))
        appMenu.addItem(item("Install Screen Saver…", "install", ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide Lumen", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: "Quit Lumen", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        let appItem = NSMenuItem(); appItem.submenu = appMenu; main.addItem(appItem)

        let view = NSMenu(title: "View")
        view.addItem(item("Next Theme", "next", "]"))
        view.addItem(item("Previous Theme", "prev", "["))
        view.addItem(item("Next Colourway", "colorway", "k"))
        view.addItem(item("Next Clock Style", "style", "l"))
        view.addItem(.separator())
        view.addItem(item("Toggle Full Screen", "fullscreen", "f", [.command, .control]))
        let viewItem = NSMenuItem(); viewItem.submenu = view; main.addItem(viewItem)

        let win = NSMenu(title: "Window")
        win.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        win.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        let winItem = NSMenuItem(); winItem.submenu = win; main.addItem(winItem)
        NSApp.mainMenu = main
        NSApp.windowsMenu = win
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
