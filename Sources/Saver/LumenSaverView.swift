import ScreenSaver

/// Entry point loaded by macOS (NSPrincipalClass in the .saver Info.plist).
@objc(LumenSaverView)
final class LumenSaverView: ScreenSaverView {
    static let moduleName = "com.lumen.screensaver"

    private let settings: Settings
    private var content: LumenView?
    private var panel: SettingsWindowController?

    override init?(frame: NSRect, isPreview: Bool) {
        settings = Settings(defaults: ScreenSaverDefaults(forModuleWithName: LumenSaverView.moduleName) ?? .standard)
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1.0 / 30
        wantsLayer = true

        let v = LumenView(frame: bounds, settings: settings, isPreview: isPreview)
        v.autoresizingMask = [.width, .height]
        addSubview(v)
        content = v

        // macOS 14+ keeps old saver instances alive after the saver is dismissed;
        // stop rendering (and leave the host process) when it tells us it is stopping.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(willStop(_:)),
            name: Notification.Name("com.apple.screensaver.willstop"), object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    override func startAnimation() {
        super.startAnimation()
        content?.start()
    }

    override func stopAnimation() {
        super.stopAnimation()
        content?.stop()
    }

    override func animateOneFrame() {}

    override func draw(_ rect: NSRect) {
        NSColor.black.setFill()
        rect.fill()
    }

    @objc private func willStop(_ n: Notification) {
        content?.stop()
        if !isPreview, #available(macOS 14.0, *) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { exit(0) }
        }
    }

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        let c = SettingsWindowController(settings: settings, asSheet: true)
        panel = c
        return c.window
    }
}
