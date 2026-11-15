import AppKit

/// Content view of the main window: the Lumen picture plus an auto-hiding control bar.
final class PreviewRootView: NSView {
    var onSettings: (() -> Void)?
    var onFullScreen: (() -> Void)?
    var onInstall: (() -> Void)?
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onClock: (() -> Void)?
    var onEscape: (() -> Void)?

    private let lumen: LumenView
    private let settings: Settings
    private let bar = NSVisualEffectView()
    private let sceneLabel = NSTextField(labelWithString: "")
    private let toast = NSTextField(labelWithString: "")
    private var idleTimer: Timer?
    private var fullScreen = false
    private var barVisible = true

    init(lumen: LumenView, settings: Settings) {
        self.lumen = lumen
        self.settings = settings
        super.init(frame: lumen.frame)
        wantsLayer = true
        lumen.frame = bounds
        lumen.autoresizingMask = [.width, .height]
        addSubview(lumen)
        buildBar()
        buildToast()
        lumen.onSceneChange = { [weak self] s in self?.sceneLabel.stringValue = s.name }
        if let s = lumen.currentScene { sceneLabel.stringValue = s.name }
        scheduleHide()
    }
    required init?(coder: NSCoder) { fatalError() }

    deinit { idleTimer?.invalidate() }

    override var acceptsFirstResponder: Bool { true }

    // MARK: Bar

    private func button(_ title: String, symbol: String?, _ action: @escaping () -> Void) -> NSButton {
        let handler = ClosureTarget(action)
        targets.append(handler)
        let b = NSButton(title: title, target: handler, action: #selector(ClosureTarget.fire))
        b.bezelStyle = .rounded
        b.controlSize = .regular
        if let symbol, let img = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            b.image = img
            b.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        }
        if title.isEmpty { b.setAccessibilityLabel(symbol ?? "") }
        return b
    }

    private var targets: [ClosureTarget] = []

    private func buildBar() {
        bar.material = .hudWindow
        bar.blendingMode = .withinWindow
        bar.state = .active
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 16
        bar.layer?.masksToBounds = true
        bar.translatesAutoresizingMaskIntoConstraints = false

        let prev = button("", symbol: "chevron.left") { [weak self] in self?.onPrevious?() }
        prev.toolTip = "Previous scene (←)"
        let next = button("", symbol: "chevron.right") { [weak self] in self?.onNext?() }
        next.toolTip = "Next scene (→)"
        sceneLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        sceneLabel.alignment = .center
        sceneLabel.textColor = .white
        sceneLabel.translatesAutoresizingMaskIntoConstraints = false
        sceneLabel.widthAnchor.constraint(equalToConstant: 130).isActive = true

        let clock = button("Clock", symbol: "clock") { [weak self] in self?.onClock?() }
        clock.toolTip = "Next clock face (C)"
        let sett = button("Settings…", symbol: nil) { [weak self] in self?.onSettings?() }
        let full = button("Full Screen", symbol: "arrow.up.left.and.arrow.down.right") { [weak self] in self?.onFullScreen?() }
        let install = button("Install Screen Saver…", symbol: nil) { [weak self] in self?.onInstall?() }

        let div = NSBox()
        div.boxType = .separator
        div.translatesAutoresizingMaskIntoConstraints = false
        div.heightAnchor.constraint(equalToConstant: 20).isActive = true

        let stack = NSStackView(views: [prev, sceneLabel, next, div, clock, sett, full, install])
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(stack)
        addSubview(bar)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: bar.topAnchor),
            stack.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            bar.centerXAnchor.constraint(equalTo: centerXAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -28),
        ])
    }

    private func buildToast() {
        toast.font = .systemFont(ofSize: 15, weight: .medium)
        toast.textColor = .white
        toast.alignment = .center
        toast.wantsLayer = true
        toast.drawsBackground = false
        toast.alphaValue = 0
        toast.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -14),
        ])
    }

    /// Brief on-screen confirmation (e.g. the name of the clock face just selected).
    func flash(_ text: String) {
        toast.stringValue = text
        toast.alphaValue = 1
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 1.2
            ctx.allowsImplicitAnimation = true
            toast.animator().alphaValue = 0
        }
    }

    func setFullScreen(_ on: Bool) {
        fullScreen = on
        if on { setBar(visible: false) } else { setBar(visible: true); scheduleHide() }
        window?.makeFirstResponder(self)
    }

    private func setBar(visible: Bool) {
        guard visible != barVisible else { return }
        barVisible = visible
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            bar.animator().alphaValue = visible ? 1 : 0
        }
    }

    private func scheduleHide() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.fullScreen {
                NSCursor.setHiddenUntilMouseMoves(true)
                return
            }
            // Keep the bar while the pointer is over it.
            if let w = self.window {
                let p = self.convert(w.mouseLocationOutsideOfEventStream, from: nil)
                if self.bar.frame.insetBy(dx: -10, dy: -10).contains(p) { self.scheduleHide(); return }
            }
            self.setBar(visible: false)
        }
    }

    // MARK: Mouse / keyboard

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        if !fullScreen { setBar(visible: true) }
        scheduleHide()
    }

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .control, .option])
        switch event.keyCode {
        case 53: onEscape?()
        case 124 where mods.isEmpty: onNext?()
        case 123 where mods.isEmpty: onPrevious?()
        default:
            if mods.isEmpty, event.charactersIgnoringModifiers?.lowercased() == "f" { onFullScreen?() }
            else { super.keyDown(with: event) }
        }
    }

    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

final class ClosureTarget: NSObject {
    let fn: () -> Void
    init(_ fn: @escaping () -> Void) { self.fn = fn }
    @objc func fire() { fn() }
}
