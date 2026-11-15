import AppKit

// MARK: - Small building blocks

/// Target object that forwards a control's action to a closure.
private final class Action: NSObject {
    let fn: (NSControl) -> Void
    init(_ fn: @escaping (NSControl) -> Void) { self.fn = fn }
    @objc func fire(_ sender: Any?) { if let c = sender as? NSControl { fn(c) } }
}

private final class PanelWindow: NSWindow {
    var onCancel: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Root content view with a solid dark background (no reliance on window chrome).
private final class PanelBackground: NSView {
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); wantsLayer = true; layer?.backgroundColor = NSColor(white: 0.115, alpha: 1).cgColor }
}

/// Clickable rounded card with a selected state.
private class Card: NSView {
    var onClick: (() -> Void)?
    var isSelected = false { didSet { restyle() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        restyle()
    }
    required init?(coder: NSCoder) { fatalError() }

    func restyle() {
        let accent = NSColor.controlAccentColor
        layer?.backgroundColor = (isSelected ? accent.withAlphaComponent(0.22) : NSColor(white: 1, alpha: 0.055)).cgColor
        layer?.borderColor = (isSelected ? accent.withAlphaComponent(0.9) : NSColor(white: 1, alpha: 0.08)).cgColor
    }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override var acceptsFirstResponder: Bool { false }
}

private func drawSwatches(_ colors: [NSColor], origin: NSPoint, diameter: CGFloat, spacing: CGFloat) {
    for (i, c) in colors.enumerated() {
        let r = NSRect(x: origin.x + CGFloat(i) * (diameter + spacing), y: origin.y, width: diameter, height: diameter)
        c.setFill()
        let p = NSBezierPath(ovalIn: r)
        p.fill()
        NSColor(white: 1, alpha: 0.22).setStroke()
        p.lineWidth = 0.5
        p.stroke()
    }
}

private final class PaletteTile: Card {
    let swatches: [NSColor]
    init(name: String, swatches: [NSColor]) {
        self.swatches = swatches
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: name)
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
        ])
        if swatches.isEmpty {
            let img = NSImageView()
            img.image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: nil)
            img.contentTintColor = .secondaryLabelColor
            img.translatesAutoresizingMaskIntoConstraints = false
            addSubview(img)
            NSLayoutConstraint.activate([
                img.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                img.topAnchor.constraint(equalTo: topAnchor, constant: 6),
                img.widthAnchor.constraint(equalToConstant: 18),
                img.heightAnchor.constraint(equalToConstant: 18),
            ])
        }
        setAccessibilityRole(.button)
        setAccessibilityLabel(name)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawSwatches(swatches, origin: NSPoint(x: 9, y: bounds.height - 6 - 17), diameter: 17, spacing: 5)
    }
}

private final class SceneRow: Card {
    let sceneID: String
    let check: NSButton
    let swatches: [NSColor]

    init(scene: SceneDescriptor, check: NSButton) {
        sceneID = scene.id
        self.check = check
        swatches = Palette.named(scene.palette).swatches
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let name = NSTextField(labelWithString: scene.name)
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        name.lineBreakMode = .byTruncatingTail
        let blurb = NSTextField(labelWithString: scene.blurb)
        blurb.font = .systemFont(ofSize: 11)
        blurb.textColor = .secondaryLabelColor
        blurb.lineBreakMode = .byTruncatingTail
        blurb.maximumNumberOfLines = 1
        let text = NSStackView(views: [name, blurb])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2

        check.translatesAutoresizingMaskIntoConstraints = false
        text.translatesAutoresizingMaskIntoConstraints = false
        addSubview(check)
        addSubview(text)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            check.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            check.centerYAnchor.constraint(equalTo: centerYAnchor),
            text.leadingAnchor.constraint(equalTo: check.trailingAnchor, constant: 8),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
            text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -112),
        ])
        setAccessibilityRole(.button)
        setAccessibilityLabel(scene.name)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawSwatches(swatches, origin: NSPoint(x: bounds.width - 12 - 4 * 14 - 3 * 4, y: (bounds.height - 14) / 2), diameter: 14, spacing: 4)
    }
}

private final class SideItem: Card {
    private let icon = NSImageView()
    private let label: NSTextField
    init(title: String, symbol: String) {
        label = NSTextField(labelWithString: title)
        super.init(frame: .zero)
        layer?.borderWidth = 0
        layer?.cornerRadius = 7
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        icon.imageScaling = .scaleProportionallyDown
        label.font = .systemFont(ofSize: 13, weight: .medium)
        for v in [icon, label] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 20),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        restyle()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func restyle() {
        layer?.borderWidth = 0
        layer?.backgroundColor = (isSelected ? NSColor.controlAccentColor.withAlphaComponent(0.30) : NSColor.clear).cgColor
        icon.contentTintColor = isSelected ? .white : .secondaryLabelColor
        label.textColor = isSelected ? .white : .secondaryLabelColor
    }
}

private final class PositionButton: NSView {
    var onClick: (() -> Void)?
    var isSelected = false { didSet { needsDisplay = true } }
    override var acceptsFirstResponder: Bool { false }
    override var intrinsicContentSize: NSSize { NSSize(width: 38, height: 26) }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let p = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        (isSelected ? NSColor.controlAccentColor : NSColor(white: 1, alpha: 0.08)).setFill()
        p.fill()
        NSColor(white: 1, alpha: isSelected ? 0.0 : 0.12).setStroke()
        p.lineWidth = 1
        p.stroke()
        let d: CGFloat = isSelected ? 8 : 5
        (isSelected ? NSColor.white : NSColor(white: 1, alpha: 0.4)).setFill()
        NSBezierPath(ovalIn: NSRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)).fill()
    }
}

// MARK: - Controller

final class SettingsWindowController: NSObject, NSTextFieldDelegate {
    let window: NSWindow

    private let settings: Settings
    private let asSheet: Bool
    private let preview: LumenView
    private let captionTitle = NSTextField(labelWithString: "")
    private let captionBlurb = NSTextField(wrappingLabelWithString: "")
    private var actions: [Action] = []
    private var refreshers: [() -> Void] = []
    private var sidebarButtons: [SideItem] = []
    private var pages: [NSView] = []
    private var pageHost = NSView()
    private var currentTab = 0
    private var observers: [NSObjectProtocol] = []
    private var cityChecks: [(id: String, button: NSButton)] = []
    private var messageField: NSTextField?

    private static let tabNames = ["Scenes", "Look", "Clock", "Extras"]
    private static let tabIcons = ["photo.on.rectangle.angled", "paintpalette", "clock", "sparkles"]

    init(settings: Settings, asSheet: Bool) {
        self.settings = settings
        self.asSheet = asSheet
        preview = LumenView(frame: NSRect(x: 0, y: 0, width: 320, height: 200), settings: settings, isPreview: true)
        let w = PanelWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
                            styleMask: asSheet ? [.titled] : [.titled, .closable, .miniaturizable],
                            backing: .buffered, defer: false)
        window = w
        super.init()
        w.title = "Lumen Settings"
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.onCancel = { [weak self] in self?.done() }
        buildUI()
        refreshAll()
        selectTab(0)

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: w, queue: .main) { [weak self] _ in
            self?.preview.start()
        })
        observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            self?.preview.stop()
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        preview.stop()
    }

    /// Selects a section (0 Scenes, 1 Look, 2 Clock, 3 Extras).
    func selectTab(_ index: Int) {
        let i = min(max(index, 0), pages.count - 1)
        currentTab = i
        for (n, p) in pages.enumerated() { p.isHidden = n != i }
        for (n, b) in sidebarButtons.enumerated() { b.isSelected = n == i }
    }

    @objc func done() {
        preview.stop()
        if asSheet, window.sheetParent != nil {
            window.sheetParent?.endSheet(window)
        } else {
            window.close()
        }
    }

    // MARK: Helpers

    private func wire<C: NSControl>(_ c: C, _ fn: @escaping (C) -> Void) -> C {
        let a = Action { fn($0 as! C) }
        actions.append(a)
        c.target = a
        c.action = #selector(Action.fire(_:))
        return c
    }

    private func refresh(_ fn: @escaping () -> Void) { refreshers.append(fn); fn() }

    private func refreshAll() { refreshers.forEach { $0() } }

    private func rowLabel(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = .systemFont(ofSize: 13)
        l.textColor = .secondaryLabelColor
        l.alignment = .right
        return l
    }

    private func heading(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s.uppercased())
        l.font = .systemFont(ofSize: 10.5, weight: .semibold)
        l.textColor = .tertiaryLabelColor
        return l
    }

    private func slider(min lo: Double, max hi: Double, get: @escaping () -> Double,
                        set: @escaping (Double) -> Void, format: @escaping (Double) -> String) -> NSView {
        let value = NSTextField(labelWithString: "")
        value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.alignment = .right
        value.translatesAutoresizingMaskIntoConstraints = false
        value.widthAnchor.constraint(equalToConstant: 54).isActive = true
        let s = wire(NSSlider(value: lo, minValue: lo, maxValue: hi, target: nil, action: nil)) { s in
            set(s.doubleValue)
            value.stringValue = format(s.doubleValue)
        }
        s.isContinuous = true
        s.translatesAutoresizingMaskIntoConstraints = false
        s.widthAnchor.constraint(equalToConstant: 230).isActive = true
        refresh { let v = get(); s.doubleValue = v; value.stringValue = format(v) }
        let stack = NSStackView(views: [s, value])
        stack.spacing = 10
        return stack
    }

    private func check(_ title: String, get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> NSButton {
        let b = wire(NSButton(checkboxWithTitle: title, target: nil, action: nil)) { set($0.state == .on) }
        refresh { b.state = get() ? .on : .off }
        return b
    }

    private func popup(_ items: [String], get: @escaping () -> Int, set: @escaping (Int) -> Void) -> NSPopUpButton {
        let p = wire(NSPopUpButton(frame: .zero, pullsDown: false)) { set($0.indexOfSelectedItem) }
        p.addItems(withTitles: items)
        p.translatesAutoresizingMaskIntoConstraints = false
        p.widthAnchor.constraint(equalToConstant: 230).isActive = true
        refresh { p.selectItem(at: get()) }
        return p
    }

    private func form(_ rows: [(String, NSView?)]) -> NSGridView {
        let grid = NSGridView(views: rows.map { [rowLabel($0.0), $0.1 ?? NSGridCell.emptyContentView] })
        grid.columnSpacing = 14
        grid.rowSpacing = 11
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = 104
        grid.column(at: 1).xPlacement = .leading
        grid.rowAlignment = .none
        for i in 0..<grid.numberOfRows { grid.row(at: i).yPlacement = .center }
        return grid
    }

    private func separator() -> NSView {
        let b = NSBox()
        b.boxType = .separator
        return b
    }

    private func page(_ views: [NSView]) -> NSView {
        let host = NSView()
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: host.topAnchor),
            stack.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
        for v in views where v is NSBox { v.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        return host
    }

    // MARK: Build

    private func buildUI() {
        let content = PanelBackground()
        window.contentView = content

        // Left column: preview, caption, sidebar.
        preview.wantsLayer = true
        preview.layer?.cornerRadius = 12
        preview.layer?.masksToBounds = true
        preview.layer?.borderWidth = 1
        preview.layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
        preview.translatesAutoresizingMaskIntoConstraints = false

        captionTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        captionTitle.lineBreakMode = .byTruncatingTail
        captionBlurb.font = .systemFont(ofSize: 12)
        captionBlurb.textColor = .secondaryLabelColor
        captionBlurb.maximumNumberOfLines = 3
        captionBlurb.preferredMaxLayoutWidth = 320
        let caption = NSStackView(views: [captionTitle, captionBlurb])
        caption.orientation = .vertical
        caption.alignment = .leading
        caption.spacing = 3
        preview.onSceneChange = { [weak self] s in self?.setCaption(s) }
        if let s = preview.currentScene { setCaption(s) }

        let sideStack = NSStackView()
        sideStack.orientation = .vertical
        sideStack.alignment = .leading
        sideStack.spacing = 4
        for (i, name) in Self.tabNames.enumerated() {
            let b = SideItem(title: name, symbol: Self.tabIcons[i])
            b.onClick = { [weak self] in self?.selectTab(i) }
            b.translatesAutoresizingMaskIntoConstraints = false
            b.heightAnchor.constraint(equalToConstant: 32).isActive = true
            b.widthAnchor.constraint(equalToConstant: 320).isActive = true
            sidebarButtons.append(b)
            sideStack.addArrangedSubview(b)
        }

        let left = NSStackView(views: [preview, caption, sideStack])
        left.orientation = .vertical
        left.alignment = .leading
        left.spacing = 14
        left.setCustomSpacing(22, after: caption)
        left.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(left)

        // Right column: stacked pages.
        pageHost.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(pageHost)
        pages = [scenesPage(), lookPage(), clockPage(), extrasPage()]
        for p in pages {
            p.translatesAutoresizingMaskIntoConstraints = false
            pageHost.addSubview(p)
            NSLayoutConstraint.activate([
                p.topAnchor.constraint(equalTo: pageHost.topAnchor),
                p.leadingAnchor.constraint(equalTo: pageHost.leadingAnchor),
                p.trailingAnchor.constraint(equalTo: pageHost.trailingAnchor),
                p.bottomAnchor.constraint(equalTo: pageHost.bottomAnchor),
            ])
        }

        // Bottom bar.
        let reset = wire(NSButton(title: "Reset to Defaults", target: nil, action: nil)) { [weak self] _ in
            self?.settings.reset()
            self?.refreshAll()
        }
        let doneButton = NSButton(title: "Done", target: self, action: #selector(done))
        doneButton.keyEquivalent = "\r"
        doneButton.bezelStyle = .rounded
        doneButton.controlSize = .large
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        reset.translatesAutoresizingMaskIntoConstraints = false
        reset.controlSize = .large
        let rule = NSBox()
        rule.boxType = .separator
        rule.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(rule)
        content.addSubview(reset)
        content.addSubview(doneButton)

        let m: CGFloat = 20
        NSLayoutConstraint.activate([
            left.topAnchor.constraint(equalTo: content.topAnchor, constant: m),
            left.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: m),
            left.widthAnchor.constraint(equalToConstant: 320),
            preview.widthAnchor.constraint(equalToConstant: 320),
            preview.heightAnchor.constraint(equalToConstant: 200),

            pageHost.topAnchor.constraint(equalTo: content.topAnchor, constant: m),
            pageHost.leadingAnchor.constraint(equalTo: left.trailingAnchor, constant: 24),
            pageHost.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -m),
            pageHost.bottomAnchor.constraint(equalTo: rule.topAnchor, constant: -16),

            rule.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            rule.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            rule.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -64),

            reset.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: m),
            reset.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            doneButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -m),
            doneButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            doneButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 90),
        ])
    }

    private func setCaption(_ s: SceneDescriptor) {
        captionTitle.stringValue = s.name
        captionBlurb.stringValue = s.blurb
    }

    // MARK: Scenes

    private func scenesPage() -> NSView {
        let host = NSView()
        let scenes = SceneLibrary.all

        let hint = heading("Scenes")
        let sub = NSTextField(labelWithString: "Click a scene to show it. Tick the ones to include in rotation.")
        sub.font = .systemFont(ofSize: 12)
        sub.textColor = .secondaryLabelColor

        let listStack = NSStackView()
        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 6
        listStack.translatesAutoresizingMaskIntoConstraints = false
        var rows: [SceneRow] = []
        for sc in scenes {
            let cb = wire(NSButton(checkboxWithTitle: "", target: nil, action: nil)) { [weak self] b in
                guard let self else { return }
                var off = Set(self.settings.disabledScenes)
                if b.state == .on { off.remove(sc.id) } else { off.insert(sc.id) }
                // Keep at least one scene in rotation.
                if off.count >= scenes.count { off.remove(sc.id); b.state = .on }
                self.settings.disabledScenes = scenes.map { $0.id }.filter { off.contains($0) }
            }
            cb.toolTip = "Include in rotation"
            cb.setAccessibilityLabel("Include \(sc.name) in rotation")
            let row = SceneRow(scene: sc, check: cb)
            row.onClick = { [weak self] in
                self?.settings.sceneID = sc.id
                self?.refreshAll()
            }
            rows.append(row)
            listStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
        refresh { [weak self] in
            guard let self else { return }
            let off = Set(self.settings.disabledScenes)
            for r in rows {
                r.isSelected = r.sceneID == self.settings.sceneID
                r.check.state = off.contains(r.sceneID) ? .off : .on
            }
        }

        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(listStack)
        NSLayoutConstraint.activate([
            listStack.topAnchor.constraint(equalTo: doc.topAnchor),
            listStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            listStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            listStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
        ])
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .overlay
        scroll.documentView = doc
        scroll.translatesAutoresizingMaskIntoConstraints = false
        doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true

        let modeLabels = Settings.Rotation.allCases.map { $0.title }
        let mode = popup(modeLabels,
                         get: { [unowned self] in Settings.Rotation.allCases.firstIndex(of: self.settings.rotation) ?? 0 },
                         set: { [unowned self] in self.settings.rotation = Settings.Rotation.allCases[$0] })
        let every = slider(min: 0.5, max: 30, get: { [unowned self] in min(max(self.settings.rotationMinutes, 0.5), 30) },
                           set: { [unowned self] in self.settings.rotationMinutes = ($0 * 2).rounded() / 2 },
                           format: { v in
                               let r = (v * 2).rounded() / 2
                               return r < 1 ? "30 sec" : (r == 1 ? "1 min" : (r.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(r)) min" : String(format: "%.1f min", r)))
                           })
        let grid = form([("Rotation", mode), ("Change every", every)])
        grid.translatesAutoresizingMaskIntoConstraints = false
        let rule = separator()
        rule.translatesAutoresizingMaskIntoConstraints = false

        for v in [hint, sub, scroll, rule, grid] as [NSView] { host.addSubview(v); v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: host.topAnchor),
            hint.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            sub.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            scroll.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            rule.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 14),
            rule.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            rule.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            grid.topAnchor.constraint(equalTo: rule.bottomAnchor, constant: 14),
            grid.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            grid.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
        return host
    }

    // MARK: Look

    private func lookPage() -> NSView {
        // Palette tiles, 4 per row.
        var tiles: [(String, PaletteTile)] = []
        let auto = PaletteTile(name: "Scene default", swatches: [])
        tiles.append(("auto", auto))
        for p in Palette.all { tiles.append((p.id, PaletteTile(name: p.name, swatches: p.swatches))) }
        for (id, t) in tiles {
            t.onClick = { [weak self] in self?.settings.paletteID = id; self?.refreshAll() }
        }
        refresh { [weak self] in
            guard let self else { return }
            for (id, t) in tiles { t.isSelected = id == self.settings.paletteID }
        }
        let perRow = 4
        let grid = NSStackView()
        grid.orientation = .vertical
        grid.alignment = .leading
        grid.spacing = 8
        var i = 0
        while i < tiles.count {
            var rowViews: [NSView] = tiles[i..<min(i + perRow, tiles.count)].map { $0.1 }
            while rowViews.count < perRow { rowViews.append(NSView()) }
            let r = NSStackView(views: rowViews)
            r.distribution = .fillEqually
            r.spacing = 8
            for v in rowViews { v.translatesAutoresizingMaskIntoConstraints = false; v.heightAnchor.constraint(equalToConstant: 46).isActive = true }
            grid.addArrangedSubview(r)
            r.widthAnchor.constraint(equalTo: grid.widthAnchor).isActive = true
            i += perRow
        }

        let s = settings
        let sliders = form([
            ("Speed", slider(min: 0.2, max: 2.5, get: { s.speed }, set: { s.speed = $0 }, format: { String(format: "%.2fx", $0) })),
            ("Intensity", slider(min: 0, max: 1, get: { s.intensity }, set: { s.intensity = $0 }, format: { "\(Int(($0 * 100).rounded()))%" })),
            ("Brightness", slider(min: 0.2, max: 1, get: { s.brightness }, set: { s.brightness = $0 }, format: { "\(Int(($0 * 100).rounded()))%" })),
        ])
        let fps = wire(NSSegmentedControl(labels: ["30 fps", "60 fps"], trackingMode: .selectOne, target: nil, action: nil)) { s.fps = $0.selectedSegment == 0 ? 30 : 60 }
        refresh { fps.selectedSegment = s.fps == 30 ? 0 : 1 }
        let quality = popup(Settings.Quality.allCases.map { $0.title },
                            get: { Settings.Quality.allCases.firstIndex(of: s.quality) ?? 1 },
                            set: { s.quality = Settings.Quality.allCases[$0] })
        let options = form([
            ("Effects", check("Vignette", get: { s.vignette }, set: { s.vignette = $0 })),
            ("", check("Film grain", get: { s.grain }, set: { s.grain = $0 })),
            ("", check("Dim at night (10 pm – 7 am)", get: { s.nightDim }, set: { s.nightDim = $0 })),
            ("Quality", quality),
            ("Frame rate", fps),
        ])
        let r1 = separator(), r2 = separator()
        let pageView = page([heading("Palette"), grid, r1, sliders, r2, options])
        grid.widthAnchor.constraint(equalTo: pageView.widthAnchor).isActive = true
        return pageView
    }

    // MARK: Clock

    private func clockPage() -> NSView {
        let s = settings
        let faces = ClockRegistry.all
        let faceIDs = faces.map { $0.id } + ["none"]
        let face = popup(faces.map { $0.name } + ["No clock"],
                         get: { faceIDs.firstIndex(of: s.clockFaceID) ?? 0 },
                         set: { s.clockFaceID = faceIDs[$0] })

        // 3x3 position picker.
        let positions = Settings.ClockPosition.allCases // row-major: top row first
        var buttons: [(Settings.ClockPosition, PositionButton)] = []
        var grid: [[NSView]] = []
        for r in 0..<3 {
            var row: [NSView] = []
            for c in 0..<3 {
                let pos = positions[r * 3 + c]
                let b = PositionButton()
                b.toolTip = pos.title
                b.setAccessibilityRole(.button)
                b.setAccessibilityLabel(pos.title)
                b.onClick = { s.clockPosition = pos; buttons.forEach { $0.1.isSelected = $0.0 == pos } }
                buttons.append((pos, b))
                row.append(b)
            }
            grid.append(row)
        }
        let posGrid = NSGridView(views: grid)
        posGrid.rowSpacing = 5
        posGrid.columnSpacing = 5
        let frameBox = NSBox()
        frameBox.boxType = .custom
        frameBox.cornerRadius = 8
        frameBox.fillColor = NSColor(white: 0, alpha: 0.35)
        frameBox.borderColor = NSColor(white: 1, alpha: 0.14)
        frameBox.borderWidth = 1
        frameBox.titlePosition = .noTitle
        frameBox.contentViewMargins = NSSize(width: 8, height: 8)
        frameBox.contentView = posGrid
        frameBox.translatesAutoresizingMaskIntoConstraints = false
        frameBox.widthAnchor.constraint(equalToConstant: 148).isActive = true
        frameBox.heightAnchor.constraint(equalToConstant: 108).isActive = true
        refresh { buttons.forEach { $0.1.isSelected = $0.0 == s.clockPosition } }

        let font = popup(Settings.FontStyle.allCases.map { $0.title },
                         get: { Settings.FontStyle.allCases.firstIndex(of: s.fontStyle) ?? 0 },
                         set: { s.fontStyle = Settings.FontStyle.allCases[$0] })
        let tint = popup(Settings.ClockTint.allCases.map { $0.title },
                         get: { Settings.ClockTint.allCases.firstIndex(of: s.clockTint) ?? 0 },
                         set: { s.clockTint = Settings.ClockTint.allCases[$0] })

        let pct: (Double) -> String = { "\(Int(($0 * 100).rounded()))%" }
        let top = form([
            ("Clock face", face),
            ("Size", slider(min: 0.1, max: 1, get: { max(s.clockSize, 0.1) }, set: { s.clockSize = $0 }, format: pct)),
            ("Opacity", slider(min: 0.2, max: 1, get: { s.clockOpacity }, set: { s.clockOpacity = $0 }, format: pct)),
            ("Position", frameBox),
            ("Font style", font),
            ("Tint", tint),
        ])
        let toggles = form([
            ("Time", check("24-hour time", get: { s.use24h }, set: { s.use24h = $0 })),
            ("", check("Show seconds", get: { s.showSeconds }, set: { s.showSeconds = $0 })),
            ("Protection", check("Slowly drift position (burn-in protection)", get: { s.burnInDrift }, set: { s.burnInDrift = $0 })),
        ])
        return page([heading("Clock"), top, separator(), toggles])
    }

    // MARK: Extras

    private func extrasPage() -> NSView {
        let s = settings
        let toggles = form([
            ("Show", check("Date", get: { s.showDate }, set: { s.showDate = $0 })),
            ("", check("Battery level", get: { s.showBattery }, set: { s.showBattery = $0 })),
            ("", check("Quote of the moment", get: { s.showQuote }, set: { s.showQuote = $0 })),
            ("", check("World clocks", get: { s.showWorldClocks }, set: { s.showWorldClocks = $0 })),
        ])

        // World cities, 3 columns, max 4 checked.
        cityChecks = []
        var cells: [NSButton] = []
        let note = NSTextField(labelWithString: "")
        note.font = .systemFont(ofSize: 11)
        note.textColor = .tertiaryLabelColor
        for city in WorldCities.all {
            let b = wire(NSButton(checkboxWithTitle: city.name, target: nil, action: nil)) { [weak self] b in
                guard let self else { return }
                var list = self.settings.worldCities.filter { id in WorldCities.all.contains { $0.id == id } }
                if b.state == .on {
                    if !list.contains(city.id) { list.append(city.id) }
                    if list.count > 4 { list.removeFirst(list.count - 4) }
                } else {
                    list.removeAll { $0 == city.id }
                }
                self.settings.worldCities = list
                self.refreshCities()
            }
            b.font = .systemFont(ofSize: 12)
            cells.append(b)
            cityChecks.append((city.id, b))
        }
        var cityRows: [[NSView]] = []
        let cols = 3
        var idx = 0
        while idx < cells.count {
            var row: [NSView] = Array(cells[idx..<min(idx + cols, cells.count)])
            while row.count < cols { row.append(NSGridCell.emptyContentView) }
            cityRows.append(row)
            idx += cols
        }
        let cityGrid = NSGridView(views: cityRows)
        cityGrid.columnSpacing = 10
        cityGrid.rowSpacing = 7
        for c in 0..<cols { cityGrid.column(at: c).width = 150; cityGrid.column(at: c).xPlacement = .leading }
        refresh { [weak self] in
            self?.refreshCities()
            note.stringValue = "Choose up to 4 cities."
        }

        let field = NSTextField()
        field.placeholderString = "Shown under the clock (optional)"
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 330).isActive = true
        messageField = field
        refresh { if field.currentEditor() == nil { field.stringValue = s.message } }
        let msg = form([("Message", field)])

        return page([heading("Widgets"), toggles, separator(), heading("World clock cities"), cityGrid, note, separator(), msg])
    }

    private func refreshCities() {
        let chosen = settings.worldCities
        let full = chosen.count >= 4
        for (id, b) in cityChecks {
            let on = chosen.contains(id)
            b.state = on ? .on : .off
            b.isEnabled = on || !full
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        if let f = obj.object as? NSTextField, f === messageField { settings.message = f.stringValue }
    }
}
