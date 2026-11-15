import AppKit

/// Split-flap cards (HH, MM and a smaller SS) with a short flip that lands exactly on the tick.
final class FlipFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "flip", name: "Flip Clock", aspect: 2.6, smooth: true) { FlipFace() }

    /// The flip occupies the last half second before a value changes.
    private let flipSpan = 0.5

    private func values(_ t: ClockTime, style: ClockStyle) -> [String] {
        let h = style.use24h ? t.hour : t.hour12
        return [String(format: "%02d", h), String(format: "%02d", t.minute), String(format: "%02d", t.second)]
    }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let cur = values(time, style: style)
        // Stateless animation: a card flips in the last 0.5 s before its value changes.
        let next = values(ClockTime(date: time.date.addingTimeInterval(1)), style: style)
        let p: Double? = time.fraction >= 1 - flipSpan ? (time.fraction - (1 - flipSpan)) / flipSpan : nil

        // Layout in units of the big card height (= 1).
        let big: CGFloat = style.showSeconds ? 0.95 : 1.25
        let gap: CGFloat = 0.08
        let sec: CGFloat = 0.55
        let secW: CGFloat = 0.52
        let secGap: CGFloat = 0.12
        let totalW = style.showSeconds ? big * 2 + gap + secGap + secW : big * 2 + gap
        let h = min(rect.height, rect.width / totalW)
        let x0 = rect.midX - totalW * h / 2
        let y0 = rect.midY - h / 2

        func card(_ i: Int, _ frame: CGRect, _ fontSize: CGFloat) {
            let flipping = p != nil && cur[i] != next[i]
            drawCard(ctx, frame, old: cur[i], new: flipping ? next[i] : cur[i],
                     progress: flipping ? p! : nil, size: fontSize, style: style)
        }
        let capRatio = style.digitFont(size: 100, weight: .semibold).capHeight / 100
        func fontSize(cardW: CGFloat, cardH: CGFloat) -> CGFloat {
            let byH = cardH * 0.58 / capRatio
            let byW = Draw.fit("00", width: cardW * 0.8, maxSize: byH) { style.digitFont(size: $0, weight: .semibold) }
            return min(byH, byW)
        }

        let hs = fontSize(cardW: big * h, cardH: h)
        card(0, CGRect(x: x0, y: y0, width: big * h, height: h), hs)
        card(1, CGRect(x: x0 + (big + gap) * h, y: y0, width: big * h, height: h), hs)
        if style.showSeconds {
            let sh = sec * h
            let sf = fontSize(cardW: secW * h, cardH: sh)
            card(2, CGRect(x: x0 + (big * 2 + gap + secGap) * h, y: y0, width: secW * h, height: sh), sf)
        }

        if !style.use24h {
            let f = style.font(size: h * 0.075, weight: .bold)
            Draw.text(time.isPM ? "PM" : "AM", font: f, color: style.accent,
                      at: CGPoint(x: x0 + h * 0.09, y: y0 + h * 0.91), anchor: CGPoint(x: 0, y: 1),
                      kern: h * 0.008, in: ctx)
        }
    }

    // MARK: card drawing

    private func drawCard(_ ctx: CGContext, _ r: CGRect, old: String, new: String, progress: Double?,
                          size: CGFloat, style: ClockStyle) {
        let radius = r.height * 0.1
        let hingeY = r.midY
        let top = CGRect(x: r.minX, y: hingeY, width: r.width, height: r.height / 2)
        let bottom = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height / 2)
        let font = style.digitFont(size: size, weight: .semibold)

        // The card's own layer lets the flap erase what is beneath it (the halves are translucent).
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        defer { ctx.endTransparencyLayer() }

        // Static halves: new on top, old below until the flap lands.
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        half(ctx, r, top, isTop: true, text: new, font: font, style: style, shade: 0)
        half(ctx, r, bottom, isTop: false, text: progress != nil ? old : new,
             font: font, style: style, shade: progress == nil ? 0 : 0.18 * (progress ?? 0))
        ctx.restoreGState()

        // Falling flap.
        if let p = progress {
            let upper = p < 0.5
            let s = upper ? cos(p * .pi) : -cos(p * .pi)
            if s > 0.01 {
                ctx.saveGState()
                ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.clip()
                ctx.translateBy(x: 0, y: hingeY)
                ctx.scaleBy(x: 1, y: CGFloat(s))
                ctx.translateBy(x: 0, y: -hingeY)
                let shade = 0.35 * (1 - s)
                ctx.setBlendMode(.clear)
                ctx.fill(upper ? top : bottom)
                ctx.setBlendMode(.normal)
                half(ctx, r, upper ? top : bottom, isTop: upper, text: upper ? old : new, font: font,
                     style: style, shade: shade)
                ctx.restoreGState()
            }
        }

        // Hinge and card outline.
        let hw = max(1, r.height * 0.012)
        ctx.setFillColor(NSColor(white: 0, alpha: 0.75).cgColor)
        ctx.fill(CGRect(x: r.minX, y: hingeY - hw / 2, width: r.width, height: hw))
        ctx.setFillColor(NSColor(white: 1, alpha: 0.07).cgColor)
        ctx.fill(CGRect(x: r.minX, y: hingeY - hw * 1.5, width: r.width, height: hw * 0.8))
        // Axle notches.
        let nr = r.height * 0.022
        ctx.setFillColor(NSColor(white: 0, alpha: 0.5).cgColor)
        ctx.fillEllipse(in: CGRect(x: r.minX - nr, y: hingeY - nr, width: nr * 2, height: nr * 2))
        ctx.fillEllipse(in: CGRect(x: r.maxX - nr, y: hingeY - nr, width: nr * 2, height: nr * 2))
        ctx.setStrokeColor(style.primary.withAlphaComponent(0.14).cgColor)
        let lw = max(1, r.height * 0.008)
        ctx.setLineWidth(lw)
        let rr = r.insetBy(dx: lw / 2, dy: lw / 2)
        ctx.addPath(CGPath(roundedRect: rr, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.strokePath()
    }

    /// One half of a card: background plus the matching half of the digits.
    private func half(_ ctx: CGContext, _ card: CGRect, _ r: CGRect, isTop: Bool, text: String,
                      font: NSFont, style: ClockStyle, shade: Double) {
        ctx.saveGState()
        ctx.clip(to: r)
        let bg = isTop ? NSColor(white: 0.07, alpha: 0.62) : NSColor(white: 0.03, alpha: 0.70)
        ctx.setFillColor(bg.cgColor)
        ctx.fill(r)
        // soft gradient toward the hinge
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            NSColor(white: 1, alpha: isTop ? 0.07 : 0.0).cgColor,
            NSColor(white: 1, alpha: isTop ? 0.0 : 0.05).cgColor,
        ] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])
        Draw.text(text, font: font, color: style.primary, at: CGPoint(x: card.midX, y: card.midY), in: ctx)
        if shade > 0 {
            ctx.setFillColor(NSColor(white: 0, alpha: CGFloat(shade)).cgColor)
            ctx.fill(r)
        }
        ctx.restoreGState()
    }
}
