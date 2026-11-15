import AppKit

/// Seven-segment LED digits built from bevelled hexagonal segments, slightly slanted.
final class SegmentFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "segment", name: "LED Segments", aspect: 3.2, smooth: false) { SegmentFace() }

    // Segment bit masks: a b c d e f g
    private static let masks: [Int] = [
        0b0111111, 0b0000110, 0b1011011, 0b1001111, 0b1100110,
        0b1101101, 0b1111101, 0b0000111, 0b1111111, 0b1101111,
    ]

    private static let slant: CGFloat = 0.09

    /// Hexagonal segment centred on its axis from p0 to p1 with thickness t.
    private func hex(_ a: CGPoint, _ b: CGPoint, t: CGFloat) -> CGPath {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = hypot(dx, dy)
        let ux = dx / len, uy = dy / len
        let nx = -uy * t / 2, ny = ux * t / 2
        let sx = ux * t / 2, sy = uy * t / 2
        let path = CGMutablePath()
        path.move(to: a)
        path.addLine(to: CGPoint(x: a.x + sx + nx, y: a.y + sy + ny))
        path.addLine(to: CGPoint(x: b.x - sx + nx, y: b.y - sy + ny))
        path.addLine(to: b)
        path.addLine(to: CGPoint(x: b.x - sx - nx, y: b.y - sy - ny))
        path.addLine(to: CGPoint(x: a.x + sx - nx, y: a.y + sy - ny))
        path.closeSubpath()
        return path
    }

    /// Draws one digit with its bottom-left at `origin` (before slant), height `h`. digit nil = all off.
    private func digit(_ ctx: CGContext, _ value: Int?, origin: CGPoint, h: CGFloat, on: NSColor, off: NSColor) {
        let w = h * 0.54, t = h * 0.14, g = t * 0.12
        let mask = value.map { SegmentFace.masks[$0] } ?? 0
        let L = t / 2, Rr = w - t / 2
        let yT = h - t / 2, yM = h / 2, yB = t / 2
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x, y: origin.y + y) }
        let s = g * 2.2          // tip set-back from the junction centres
        let hx0 = L + s, hx1 = Rr - s
        // a b c d e f g
        let segs: [(CGPoint, CGPoint)] = [
            (P(hx0, yT), P(hx1, yT)),                  // a
            (P(Rr, yT - s), P(Rr, yM + s)),            // b
            (P(Rr, yM - s), P(Rr, yB + s)),            // c
            (P(hx0, yB), P(hx1, yB)),                  // d
            (P(L, yM - s), P(L, yB + s)),              // e
            (P(L, yT - s), P(L, yM + s)),              // f
            (P(hx0, yM), P(hx1, yM)),                  // g
        ]
        for (i, seg) in segs.enumerated() {
            let lit = mask & (1 << i) != 0
            let path = hex(seg.0, seg.1, t: t - g)
            ctx.addPath(path)
            ctx.setFillColor((lit ? on : off).cgColor)
            ctx.fillPath()
            if lit {
                // Bevel: a lighter inner hexagon and a darker lower edge.
                let inner = hex(seg.0, seg.1, t: (t - g) * 0.46)
                ctx.addPath(inner)
                ctx.setFillColor(NSColor(white: 1, alpha: 0.28).cgColor)
                ctx.fillPath()
            }
        }
    }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let hour = style.use24h ? time.hour : time.hour12
        let hd: [Int?] = [(!style.use24h && hour < 10) ? nil : hour / 10, hour % 10]
        let md: [Int?] = [time.minute / 10, time.minute % 10]
        let sd: [Int?] = [time.second / 10, time.second % 10]

        // Layout in units of the big digit height (=1).
        let w: CGFloat = 0.54, pairGap: CGFloat = 0.1, colon: CGFloat = 0.36
        let secScale: CGFloat = 0.5, secGap: CGFloat = 0.14
        let pairW = 2 * w + pairGap
        var total = pairW * 2 + colon
        if style.showSeconds { total += secGap + (2 * w + pairGap) * secScale }
        let sl = SegmentFace.slant
        let slantPad = sl   // extra width the top shifts right by (for height 1)
        let H = min(rect.height, rect.width / (total + slantPad))
        let x0 = rect.midX - (total + slantPad) * H / 2
        let y0 = rect.midY - H / 2

        let on = style.primary
        let off = style.primary.withAlphaComponent(0.08)

        ctx.saveGState()
        // Shear: x += slant * (y - y0) around the baseline.
        ctx.translateBy(x: 0, y: y0)
        ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: sl, d: 1, tx: 0, ty: 0))
        ctx.translateBy(x: 0, y: -y0)

        var x = x0
        digit(ctx, hd[0], origin: CGPoint(x: x, y: y0), h: H, on: on, off: off)
        digit(ctx, hd[1], origin: CGPoint(x: x + (w + pairGap) * H, y: y0), h: H, on: on, off: off)
        x += pairW * H
        // Colon (steady).
        let ds = H * 0.115
        let cx = x + colon * H / 2
        ctx.setFillColor(on.cgColor)
        for fy in [0.3, 0.7] as [CGFloat] {
            ctx.fill(CGRect(x: cx - ds / 2, y: y0 + fy * H - ds / 2, width: ds, height: ds))
        }
        x += colon * H
        digit(ctx, md[0], origin: CGPoint(x: x, y: y0), h: H, on: on, off: off)
        digit(ctx, md[1], origin: CGPoint(x: x + (w + pairGap) * H, y: y0), h: H, on: on, off: off)
        x += pairW * H

        if style.showSeconds {
            x += secGap * H
            let sh = H * secScale
            let sOn = style.accent, sOff = style.accent.withAlphaComponent(0.1)
            digit(ctx, sd[0], origin: CGPoint(x: x, y: y0), h: sh, on: sOn, off: sOff)
            digit(ctx, sd[1], origin: CGPoint(x: x + (w + pairGap) * sh, y: y0), h: sh, on: sOn, off: sOff)
        }
        ctx.restoreGState()

        if !style.use24h {
            // AM/PM tag above the seconds digits (or at the right end).
            let f = style.font(size: H * 0.13, weight: .bold)
            let tx = x0 + (total + slantPad) * H
            Draw.text(time.isPM ? "PM" : "AM", font: f, color: style.accent,
                      at: CGPoint(x: tx, y: y0 + H), anchor: CGPoint(x: 1, y: 1), kern: H * 0.015, in: ctx)
        }
    }
}
