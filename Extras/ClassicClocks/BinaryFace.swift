import AppKit

/// Binary-coded decimal columns of dots: H H : M M : S S.
final class BinaryFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "binary", name: "Binary", aspect: 1.6, smooth: false) { BinaryFace() }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let hour = style.use24h ? time.hour : time.hour12
        var digits = [hour / 10, hour % 10, time.minute / 10, time.minute % 10]
        var bits = [2, 4, 3, 4]
        var colors: [NSColor] = [style.primary, style.primary, style.primary, style.primary]
        if style.showSeconds {
            digits += [time.second / 10, time.second % 10]
            bits += [3, 4]
            colors += [style.accent, style.accent]
        }
        let n = digits.count
        let groups = n / 2

        // Layout in units of the dot pitch p.
        let dot: CGFloat = 0.72, groupGap: CGFloat = 0.7, labelGap: CGFloat = 0.4, labelH: CGFloat = 0.42
        let totalW = CGFloat(n - 1) + CGFloat(groups - 1) * groupGap + dot
        let totalH = 3 + dot + labelGap + labelH
        let p = min(rect.width / totalW, rect.height / totalH)
        let x0 = rect.midX - totalW * p / 2 + dot * p / 2
        let top = rect.midY + totalH * p / 2
        let bottomRowY = top - dot * p / 2 - 3 * p       // centre of the lowest dot row
        let labelFont = style.digitFont(size: p * 0.5, weight: .medium)
        let showLabels = p > 14

        for i in 0..<n {
            let x = x0 + (CGFloat(i) + CGFloat(i / 2) * groupGap) * p
            for b in 0..<bits[i] {
                let y = bottomRowY + CGFloat(b) * p
                let on = (digits[i] >> b) & 1 == 1
                let r = CGRect(x: x - dot * p / 2, y: y - dot * p / 2, width: dot * p, height: dot * p)
                if on {
                    ctx.setFillColor(colors[i].cgColor)
                    ctx.fillEllipse(in: r)
                } else {
                    let lw = max(1, p * 0.06)
                    ctx.setStrokeColor(style.secondary.withAlphaComponent(0.3).cgColor)
                    ctx.setLineWidth(lw)
                    ctx.strokeEllipse(in: r.insetBy(dx: lw / 2, dy: lw / 2))
                }
            }
            if showLabels {
                Draw.text("\(digits[i])", font: labelFont, color: style.secondary,
                          at: CGPoint(x: x, y: bottomRowY - dot * p / 2 - labelGap * p), anchor: CGPoint(x: 0.5, y: 1), in: ctx)
            }
        }

        if !style.use24h {
            Draw.text(time.isPM ? "PM" : "AM", font: style.font(size: p * 0.55, weight: .semibold), color: style.accent,
                      at: CGPoint(x: x0 - dot * p / 2, y: top), anchor: CGPoint(x: 0, y: 1), kern: p * 0.06, in: ctx)
        }
    }
}
