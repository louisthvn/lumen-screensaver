import SwiftUI
import AppKit

/// Bridges Settings (UserDefaults) to SwiftUI.
final class SettingsStore: ObservableObject {
    let settings: Settings
    private var token: NSObjectProtocol?
    init(_ settings: Settings) {
        self.settings = settings
        token = NotificationCenter.default.addObserver(forName: Settings.didChange, object: settings, queue: .main) { [weak self] _ in
            self?.objectWillChange.send()
        }
    }
    deinit { if let token { NotificationCenter.default.removeObserver(token) } }

    func bind<T>(_ get: @escaping (Settings) -> T, _ set: @escaping (Settings, T) -> Void) -> Binding<T> {
        Binding(get: { get(self.settings) }, set: { set(self.settings, $0) })
    }
}

/// A live, running copy of the screensaver.
struct LumenPreview: NSViewRepresentable {
    let settings: Settings
    func makeNSView(context: Context) -> LumenView {
        let v = LumenView(frame: .zero, settings: settings, isPreview: true)
        v.start()
        return v
    }
    func updateNSView(_ nsView: LumenView, context: Context) {}
    static func dismantleNSView(_ nsView: LumenView, coordinator: ()) { nsView.stop() }
}

private func thumbnail(for theme: Theme) -> NSImage? {
    guard let dir = Bundle(for: SettingsStore.self).resourceURL?.appendingPathComponent("Thumbs") else { return nil }
    let id = theme.artwork?.id ?? theme.scene
    return NSImage(contentsOf: dir.appendingPathComponent(id + ".png"))
}

private struct ThemeCard: View {
    let theme: Theme
    let selected: Bool
    let included: Bool
    let showsInclude: Bool
    let onSelect: () -> Void
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let img = thumbnail(for: theme) {
                        Image(nsImage: img).resizable().aspectRatio(16.0 / 10.0, contentMode: .fill)
                    } else {
                        Rectangle().fill(.quaternary).aspectRatio(16.0 / 10.0, contentMode: .fill)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 3 : 1))
                if showsInclude {
                    Button(action: onToggle) {
                        Image(systemName: included ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .shadow(radius: 2)
                    }
                    .buttonStyle(.plain)
                    .padding(7)
                    .help(included ? "Included in rotation" : "Skipped in rotation")
                }
            }
            Text(theme.name).font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? .primary : .secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }
}

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    var onDone: () -> Void
    private var s: Settings { store.settings }

    private var theme: Theme { ThemeLibrary.theme(id: s.themeID) }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ text: String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range)
                Text(text).monospacedDigit().foregroundStyle(.secondary).frame(width: 54, alignment: .trailing)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                // Left: preview + themes
                VStack(alignment: .leading, spacing: 14) {
                    LumenPreview(settings: s)
                        .aspectRatio(16.0 / 10.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.12)))
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 12)], spacing: 12) {
                            ForEach(ThemeLibrary.all) { t in
                                ThemeCard(theme: t, selected: t.id == s.themeID,
                                          included: !s.disabledThemes.contains(t.id),
                                          showsInclude: s.rotation != .off,
                                          onSelect: { s.themeID = t.id },
                                          onToggle: {
                                              var off = s.disabledThemes
                                              if let i = off.firstIndex(of: t.id) { off.remove(at: i) } else { off.append(t.id) }
                                              s.disabledThemes = off
                                          })
                            }
                        }
                        .padding(.horizontal, 2).padding(.bottom, 4)
                    }
                }
                .padding(20)
                .frame(width: 420)

                // Right: options
                Form {
                    Section("Theme") {
                        let ways = theme.artwork?.colorways ?? []
                        if ways.count > 1 {
                            Picker("Colourway", selection: Binding(
                                get: { min(s.colorway(for: theme.id), ways.count - 1) },
                                set: { s.setColorway($0, for: theme.id) })) {
                                ForEach(Array(ways.enumerated()), id: \.offset) { i, w in Text(w.name).tag(i) }
                            }
                        }
                        Picker("Clock style", selection: Binding(
                            get: { s.layoutOverride(for: theme.id)?.rawValue ?? "" },
                            set: { s.setLayoutOverride(Theme.Layout(rawValue: $0), for: theme.id) })) {
                            Text("Default (\(theme.layout.title))").tag("")
                            Divider()
                            ForEach(Theme.Layout.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                        Picker("Rotation", selection: store.bind({ $0.rotation }, { $0.rotation = $1 })) {
                            ForEach(Settings.Rotation.allCases) { Text($0.title).tag($0) }
                        }
                        if s.rotation != .off {
                            slider("Change every", store.bind({ $0.rotationMinutes }, { $0.rotationMinutes = $1 }), 0.5...30,
                                   s.rotationMinutes < 1 ? "30 s" : "\(Int(s.rotationMinutes.rounded())) min")
                        }
                    }
                    Section("Clock") {
                        Toggle("24-hour time", isOn: store.bind({ $0.use24h }, { $0.use24h = $1 }))
                        Toggle("Show seconds", isOn: store.bind({ $0.showSeconds }, { $0.showSeconds = $1 }))
                        Toggle("Show date and place", isOn: store.bind({ $0.showDetails }, { $0.showDetails = $1 }))
                        TextField("Place", text: store.bind({ $0.city }, { $0.city = $1 }), prompt: Text(s.resolvedCity))
                        slider("Size", store.bind({ $0.clockScale }, { $0.clockScale = $1 }), 0.6...1.4, "\(Int((s.clockScale * 100).rounded()))%")
                        Picker("Glass", selection: store.bind({ $0.glass }, { $0.glass = $1 })) {
                            ForEach(Settings.GlassStyle.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Picker("Burn-in protection", selection: store.bind({ $0.burnIn }, { $0.burnIn = $1 })) {
                            ForEach(Settings.BurnIn.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Text(s.burnIn == .strong
                             ? "Strong: the clock roams widely, moves to a new spot every two minutes, slowly changes size and is slightly dimmer. Best for OLED."
                             : s.burnIn == .standard ? "Standard: the clock drifts a little, continuously."
                             : "Off: the clock stays exactly where the theme puts it.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Picture") {
                        slider("Speed", store.bind({ $0.speed }, { $0.speed = $1 }), 0.2...2.5, String(format: "%.1f×", s.speed))
                        slider("Energy", store.bind({ $0.intensity }, { $0.intensity = $1 }), 0...1, "\(Int((s.intensity * 100).rounded()))%")
                        slider("Grain", store.bind({ $0.grain }, { $0.grain = $1 }), 0...1.6, "\(Int((s.grain * 100).rounded()))%")
                        slider("Brightness", store.bind({ $0.brightness }, { $0.brightness = $1 }), 0.2...1, "\(Int((s.brightness * 100).rounded()))%")
                        Toggle("Dim at night (10 pm – 7 am)", isOn: store.bind({ $0.nightDim }, { $0.nightDim = $1 }))
                        Picker("Quality", selection: store.bind({ $0.quality }, { $0.quality = $1 })) {
                            ForEach(Settings.Quality.allCases) { Text($0.title).tag($0) }
                        }
                        Picker("Frame rate", selection: store.bind({ $0.fps }, { $0.fps = $1 })) {
                            Text("30 fps").tag(30)
                            Text("60 fps").tag(60)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            }
            Divider()
            HStack {
                Button("Reset to Defaults") { s.reset() }
                Spacer()
                Button("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.glassProminent)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .frame(width: 900, height: 640)
    }
}

/// Window that hosts SettingsView; used as the saver's Options sheet and by the app.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let store: SettingsStore
    private let asSheet: Bool

    init(settings: Settings, asSheet: Bool) {
        self.asSheet = asSheet
        store = SettingsStore(settings)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 640),
                          styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Lumen Settings"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        super.init()
        window.delegate = self
        rebuild()
        window.center()
    }

    private func rebuild() {
        window.contentView = NSHostingView(rootView: SettingsView(store: store, onDone: { [weak self] in self?.close() }))
    }

    /// Show as a normal window (app use). Rebuilds content so the live preview restarts.
    func show() {
        if window.contentView == nil || !(window.isVisible) { rebuild() }
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        if asSheet, let parent = window.sheetParent { parent.endSheet(window) } else { window.close() }
        window.contentView = nil   // tears the preview down so it stops rendering
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            if self?.window.isVisible == false { self?.window.contentView = nil }
        }
    }
}
