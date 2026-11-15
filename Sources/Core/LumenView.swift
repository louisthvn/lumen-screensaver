import AppKit
import MetalKit
import SwiftUI

/// The whole screensaver picture: a Metal artwork with the clock typeset on top in SwiftUI,
/// using the system's Liquid Glass for panels. Used by the .saver, the companion app and
/// the settings preview.
final class LumenView: NSView {
    let settings: Settings
    let isPreview: Bool
    private var mtk: MTKView?
    private var renderer: SceneRenderer?
    private let model = OverlayModel()
    private var host: NSHostingView<ThemeOverlay>?
    private var lastSwitch = CACurrentMediaTime()
    private var appliedThemeID = ""
    private var running = false
    /// Fires on the main thread whenever the theme on screen changes.
    var onThemeChange: ((Theme) -> Void)?
    private(set) var currentTheme: Theme?

    init(frame: NSRect, settings: Settings, isPreview: Bool = false) {
        self.settings = settings
        self.isPreview = isPreview
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        if let device = MTLCreateSystemDefaultDevice(), let r = SceneRenderer(device: device) {
            let v = MTKView(frame: bounds, device: device)
            v.colorPixelFormat = .bgra8Unorm
            v.framebufferOnly = true
            v.autoResizeDrawable = false
            v.isPaused = true
            v.enableSetNeedsDisplay = false
            v.autoresizingMask = [.width, .height]
            (v.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            (v.layer as? CAMetalLayer)?.isOpaque = true
            v.delegate = r
            r.onFrame = { [weak self] in self?.frameTick() }
            addSubview(v)
            mtk = v
            renderer = r
        }
        let h = NSHostingView(rootView: ThemeOverlay(model: model))
        h.sizingOptions = []
        h.frame = bounds
        h.autoresizingMask = [.width, .height]
        addSubview(h)
        host = h

        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged(_:)),
                                               name: Settings.didChange, object: settings)
        applySettings(initial: true)
    }
    required init?(coder: NSCoder) { fatalError() }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: Lifecycle

    func start() {
        guard !running else { return }
        running = true
        lastSwitch = CACurrentMediaTime()
        mtk?.isPaused = false
    }

    func stop() {
        running = false
        mtk?.isPaused = true
    }

    // MARK: Themes

    private var playlist: [Theme] {
        let off = Set(settings.disabledThemes)
        let on = ThemeLibrary.all.filter { !off.contains($0.id) }
        return on.isEmpty ? ThemeLibrary.all : on
    }

    func show(_ theme: Theme) {
        let changed = theme.id != currentTheme?.id
        currentTheme = theme
        if changed { lastSwitch = CACurrentMediaTime() }
        guard let art = theme.artwork else { return }
        let way = art.colorway(settings.colorway(for: theme.id))
        renderer?.show(art, colorway: way)

        var st = OverlayState()
        st.theme = theme
        st.layout = settings.layout(for: theme)
        st.ink = Color(.sRGB, red: Double(way.ink.x), green: Double(way.ink.y), blue: Double(way.ink.z))
        st.dark = way.dark
        st.use24h = settings.use24h
        st.showSeconds = settings.showSeconds
        st.showDetails = settings.showDetails
        st.city = settings.resolvedCity
        st.scale = CGFloat(settings.clockScale)
        st.glass = settings.glass
        st.burnIn = isPreview ? .off : settings.burnIn
        if st != model.state || st.ink != model.state.ink { model.state = st }
        if changed { onThemeChange?(theme) }
    }

    /// Step through the playlist (+1 next, -1 previous). `random` picks any other theme.
    func advance(by step: Int = 1, random: Bool = false) {
        let list = playlist
        guard !list.isEmpty else { return }
        let idx = list.firstIndex { $0.id == currentTheme?.id }
        if random, list.count > 1 {
            show(list.filter { $0.id != currentTheme?.id }.randomElement()!)
        } else {
            show(list[((idx ?? -1) + step + list.count * 2) % list.count])
        }
    }

    // MARK: Settings

    @objc private func settingsChanged(_ n: Notification) { applySettings(initial: false) }

    private func applySettings(initial: Bool) {
        renderer?.params = RenderParams(settings)
        mtk?.preferredFramesPerSecond = settings.fps
        updateDrawableSize()

        let wanted = settings.themeID
        if wanted != appliedThemeID || currentTheme == nil {
            appliedThemeID = wanted
            var theme = ThemeLibrary.theme(id: wanted)
            if initial, settings.rotation == .shuffle, let r = playlist.randomElement() { theme = r }
            show(theme)
        } else if let t = currentTheme {
            show(t)   // refresh colourway and clock options
        }
    }

    private func updateDrawableSize() {
        guard let mtk else { return }
        let backing = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let scale: CGFloat
        switch settings.quality {
        case .low: scale = 0.6
        case .balanced: scale = 1
        case .high: scale = backing
        }
        let size = CGSize(width: max(1, (bounds.width * scale).rounded()), height: max(1, (bounds.height * scale).rounded()))
        if mtk.drawableSize != size { mtk.drawableSize = size }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateDrawableSize()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateDrawableSize()
    }

    // MARK: Per frame

    private func frameTick() {
        guard settings.rotation != .off else { return }
        if CACurrentMediaTime() - lastSwitch > settings.rotationMinutes * 60 {
            advance(random: settings.rotation == .shuffle)
        }
    }
}
