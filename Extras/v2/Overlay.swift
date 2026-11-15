import AppKit
import Metal

/// Lays out and rasterises everything shown above the scene — the clock face and the widget
/// lines — into two textures (glass + ink) that GlassCompositor turns into Liquid-Glass-style UI.
final class OverlayRenderer {
    private let settings: Settings
    private let device: MTLDevice

    /// Size of the host view in points and its backing scale.
    var viewSize: CGSize = .zero { didSet { if viewSize != oldValue { layoutDirty = true } } }
    var scale: CGFloat = 2 { didSet { if scale != oldValue { layoutDirty = true } } }
    /// Palette of the scene on screen; used when the clock tint follows the scene.
    var scenePalette = Palette.all[0] { didSet { if scenePalette.id != oldValue.id { reload() } } }
    /// Clock source (replaceable for still renders).
    var now: () -> Date = { Date() }
    var allowDrift = true

    private var descriptor: ClockFaceDescriptor?
    private var face: ClockFace?
    private var style = ClockStyle()
    private var lines: [Widgets.Line] = []
    private var widgetBase: CGFloat = 16

    // Layout, in points. `block` is in view coordinates (y up); the others are relative to it.
    private var block = CGRect.zero
    private var clockRect = CGRect.zero
    private var widgetsRect = CGRect.zero
    private var align: CGFloat = 0.5
    private var bevelPoints: CGFloat = 8

    private var glassCtx: CGContext?
    private var inkCtx: CGContext?
    private var glassTex: MTLTexture?
    private var inkTex: MTLTexture?

    private var layoutDirty = true
    private var contentDirty = true
    private var lastSecond = -1
    private var lastSmooth: CFTimeInterval = 0
    private let start = CACurrentMediaTime()

    init(settings: Settings, device: MTLDevice) {
        self.settings = settings
        self.device = device
        reload()
    }

    // MARK: Settings

    private func makeStyle() -> ClockStyle {
        var st = ClockStyle()
        st.fontStyle = settings.fontStyle
        st.use24h = settings.use24h
        st.showSeconds = settings.showSeconds
        let p = scenePalette
        switch settings.clockTint {
        case .white:
            st.primary = .white
            st.secondary = NSColor(white: 1, alpha: 0.7)
            st.accent = Palette.color(p.c).blended(withFraction: 0.35, of: .white) ?? .white
        case .palette:
            let d = Palette.color(p.d)
            st.primary = d.blended(withFraction: 0.35, of: .white) ?? d
            st.secondary = (Palette.color(p.c).blended(withFraction: 0.3, of: .white) ?? d).withAlphaComponent(0.85)
            st.accent = Palette.color(p.c)
        case .warm:
            st.primary = NSColor(srgbRed: 1, green: 0.93, blue: 0.80, alpha: 1)
            st.secondary = NSColor(srgbRed: 1, green: 0.86, blue: 0.68, alpha: 0.75)
            st.accent = NSColor(srgbRed: 1, green: 0.62, blue: 0.30, alpha: 1)
        }
        return st
    }

    /// Re-read settings and rebuild on the next tick.
    func reload() {
        let id = settings.clockFaceID
        if id != descriptor?.id {
            descriptor = ClockRegistry.all.first { $0.id == id }
            face = descriptor?.make()
        }
        style = makeStyle()
        lines = Widgets.lines(settings: settings, now: now())
        layoutDirty = true
    }

    // MARK: Widgets text

    private func font(_ role: Widgets.Line.Role) -> NSFont {
        switch role {
        case .title: return style.font(size: widgetBase * 1.25, weight: .semibold)
        case .body: return style.digitFont(size: widgetBase, weight: .medium)
        case .quiet: return style.font(size: widgetBase, weight: .regular)
        }
    }
    private var lineSpacing: CGFloat { widgetBase * 0.7 }
    private var kern: CGFloat { widgetBase * 0.02 }

    private func measureLines() -> CGSize {
        var w: CGFloat = 0, h: CGFloat = 0
        for (i, l) in lines.enumerated() {
            let f = font(l.role)
            w = max(w, Draw.size(l.text, font: f, kern: kern).width + kern * CGFloat(l.text.count))
            h += f.pointSize * 1.05 + (i > 0 ? lineSpacing : 0)
        }
        return CGSize(width: ceil(w), height: ceil(h))
    }

    // MARK: Layout

    private func layout() {
        layoutDirty = false
        contentDirty = true
        let b = CGRect(origin: .zero, size: viewSize)
        guard b.width > 20, b.height > 20 else { return }
        let margin = min(b.width, b.height) * 0.07
        let size = CGFloat(settings.clockSize)
        let maxW = b.width - 2 * margin

        var clockH: CGFloat = 0, clockW: CGFloat = 0
        if let d = descriptor {
            clockH = b.height * (0.10 + 0.42 * size)
            // Square-ish faces carry less ink per height than wide ones; give them more room.
            if d.aspect < 1.8 { clockH = min(clockH * 1.45, b.height - 2 * margin) }
            clockW = clockH * d.aspect
            if clockW > maxW { clockW = maxW; clockH = clockW / d.aspect }
        }
        let refH = descriptor == nil ? b.height * (0.2 + 0.3 * size) : min(clockH, b.height * 0.3)
        widgetBase = max(9, refH * 0.1)
        var text = measureLines()
        let panel = settings.widgetPanel
        var padX = panel ? widgetBase * 1.5 : 0, padY = panel ? widgetBase * 0.95 : 0
        if text.width + 2 * padX > maxW {
            widgetBase *= maxW / (text.width + 2 * padX)
            text = measureLines()
            padX = panel ? widgetBase * 1.5 : 0
            padY = panel ? widgetBase * 0.95 : 0
        }
        let hasWidgets = !lines.isEmpty
        let wSize = hasWidgets ? CGSize(width: text.width + 2 * padX, height: text.height + 2 * padY) : .zero
        let gap = (hasWidgets && descriptor != nil) ? clockH * 0.14 + widgetBase * 0.8 : 0
        let innerW = max(clockW, wSize.width)
        let innerH = clockH + gap + wSize.height

        let a = settings.clockPosition.anchor
        align = a.x
        let ox = margin + (b.width - 2 * margin - innerW) * a.x
        let oy = margin + (b.height - 2 * margin - innerH) * a.y

        bevelPoints = descriptor == nil ? max(3, widgetBase * 0.5) : min(max(clockH * 0.05, 3), 26)
        let pad = ceil(bevelPoints * 5 + 8)
        block = CGRect(x: ox - pad, y: oy - pad, width: innerW + 2 * pad, height: innerH + 2 * pad).integral
        let ix = ox - block.minX, iy = oy - block.minY
        clockRect = CGRect(x: ix + (innerW - clockW) * a.x, y: iy + innerH - clockH, width: clockW, height: clockH)
        widgetsRect = CGRect(x: ix + (innerW - wSize.width) * a.x, y: iy, width: wSize.width, height: wSize.height)

        // Backing stores.
        var s = scale
        let longest = max(block.width, block.height) * s
        if longest > 4096 { s *= 4096 / longest }
        let pw = max(4, Int((block.width * s).rounded())), ph = max(4, Int((block.height * s).rounded()))
        if glassTex?.width != pw || glassTex?.height != ph {
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            glassCtx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4, space: space, bitmapInfo: info)
            inkCtx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4, space: space, bitmapInfo: info)
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: pw, height: ph, mipmapped: true)
            td.usage = [.shaderRead, .renderTarget]
            glassTex = device.makeTexture(descriptor: td)
            let ti = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: pw, height: ph, mipmapped: false)
            ti.usage = .shaderRead
            inkTex = device.makeTexture(descriptor: ti)
        }
    }

    // MARK: Drawing

    private func draw(into ctx: CGContext, ink: Bool) {
        let w = CGFloat(ctx.width), h = CGFloat(ctx.height)
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let s = w / block.width
        ctx.saveGState()
        ctx.scaleBy(x: s, y: s)
        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        if ink {
            ctx.setShadow(offset: CGSize(width: 0, height: -1 * s), blur: max(2, widgetBase * 0.35) * s,
                          color: NSColor(white: 0, alpha: 0.35).cgColor)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        let time = ClockTime(date: now())
        if let face, clockRect.width > 4 {
            if ink { face.drawInk(in: ctx, rect: clockRect, time: time, style: style) }
            else { face.draw(in: ctx, rect: clockRect, time: time, style: style) }
        }
        if !lines.isEmpty {
            if ink {
                let panel = settings.widgetPanel
                let padY = panel ? widgetBase * 0.95 : 0, padX = panel ? widgetBase * 1.5 : 0
                var y = widgetsRect.maxY - padY
                for (i, l) in lines.enumerated() {
                    let f = font(l.role)
                    if i > 0 { y -= lineSpacing }
                    let rowH = f.pointSize * 1.05
                    let x = widgetsRect.minX + padX + (widgetsRect.width - 2 * padX) * align
                    Draw.text(l.text, font: f, color: l.role == .title ? style.primary : style.secondary,
                              at: CGPoint(x: x, y: y - rowH / 2), anchor: CGPoint(x: align, y: 0.5), kern: kern, in: ctx)
                    y -= rowH
                }
            } else if settings.widgetPanel {
                let r = min(widgetsRect.height / 2, widgetBase * 1.9)
                ctx.setFillColor(NSColor(white: 0.04, alpha: 1).cgColor)
                ctx.addPath(CGPath(roundedRect: widgetsRect, cornerWidth: r, cornerHeight: r, transform: nil))
                ctx.fillPath()
            }
        }
        if ink { ctx.endTransparencyLayer() }
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }

    private func redraw() -> Bool {
        guard let g = glassCtx, let k = inkCtx, let gt = glassTex, let kt = inkTex,
              let gd = g.data, let kd = k.data else { return false }
        draw(into: g, ink: false)
        draw(into: k, ink: true)
        let region = MTLRegionMake2D(0, 0, g.width, g.height)
        gt.replace(region: region, mipmapLevel: 0, withBytes: gd, bytesPerRow: g.bytesPerRow)
        kt.replace(region: region, mipmapLevel: 0, withBytes: kd, bytesPerRow: k.bytesPerRow)
        contentDirty = false
        return true
    }

    // MARK: Per frame

    /// Call once per rendered frame. `drawableScale` = drawable pixels per point.
    func tick(drawableScale: CGFloat) -> OverlayFrame? {
        guard descriptor != nil || !lines.isEmpty || settings.showDate || settings.showQuote
                || settings.showBattery || settings.showWorldClocks || !settings.message.isEmpty else { return nil }
        let t = CACurrentMediaTime()
        let date = now()
        let sec = Int(date.timeIntervalSince1970)
        if sec != lastSecond {
            lastSecond = sec
            contentDirty = true
            let fresh = Widgets.lines(settings: settings, now: date)
            if fresh != lines { lines = fresh; layoutDirty = true }
        } else if descriptor?.smooth == true, t - lastSmooth > 1.0 / 31.0 {
            lastSmooth = t
            contentDirty = true
        }
        if descriptor == nil && lines.isEmpty { return nil }
        if layoutDirty { layout() }
        var updated = false
        if contentDirty { updated = redraw() }
        guard let gt = glassTex, let kt = inkTex, block.width > 1 else { return nil }

        var dx: CGFloat = 0, dy: CGFloat = 0
        if allowDrift && settings.burnInDrift {
            let e = t - start
            let amp = min(viewSize.width, viewSize.height) * 0.018
            dx = CGFloat(sin(e / 53.0)) * amp
            dy = CGFloat(cos(e / 71.0)) * amp
        }
        let ds = Float(drawableScale)
        let frosted = settings.clockMaterial == .frosted
        let bevel = Float(bevelPoints) * ds
        return OverlayFrame(
            glass: gt, ink: kt,
            origin: SIMD2(Float(block.minX + dx) * ds, Float(viewSize.height - block.maxY - dy) * ds),
            size: SIMD2(Float(block.width) * ds, Float(block.height) * ds),
            bevel: bevel,
            tint: frosted ? 0.42 : 0.2,
            frost: frosted ? bevel * 1.6 : 0,
            opacity: Float(settings.clockOpacity),
            needsMips: updated)
    }
}
