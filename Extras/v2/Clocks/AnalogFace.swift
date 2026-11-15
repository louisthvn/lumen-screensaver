import AppKit

/// Minimal modern dial: fine minute ticks, bold hour ticks, tapered hands, thin sweeping second hand.
final class AnalogFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "analog", name: "Analog", aspect: 1, smooth: true) { AnalogFace() }

    /// Point at `angle` (turns clockwise from 12 o'clock) and radius `r` around `c`.
    private func pt(_ c: CGPoint, _ turns: Double, _ r: CGFloat) -> CGPoint {
        let a = CGFloat(turns * 2 * .pi)
        return CGPoint(x: c.x + sin(a) * r, y: c.y + cos(a) * r)
    }

    /// A tapered hand with rounded ends: wide at the pivot, narrow at the tip, tail behind the pivot.
    private func hand(_ ctx: CGContext, c: CGPoint, turns: Double, length: CGFloat, tail: CGFloat,
                      baseW: CGFloat, tipW: CGFloat, color: NSColor) {
        let a = CGFloat(turns * 2 * .pi)
        let dir = CGVector(dx: sin(a), dy: cos(a))
        let nrm = CGVector(dx: cos(a), dy: -sin(a))
        let tailP = CGPoint(x: c.x - dir.dx * tail, y: c.y - dir.dy * tail)
        let tipP = CGPoint(x: c.x + dir.dx * length, y: c.y + dir.dy * length)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: tailP.x + nrm.dx * baseW / 2, y: tailP.y + nrm.dy * baseW / 2))
        path.addLine(to: CGPoint(x: tipP.x + nrm.dx * tipW / 2, y: tipP.y + nrm.dy * tipW / 2))
        path.addLine(to: CGPoint(x: tipP.x - nrm.dx * tipW / 2, y: tipP.y - nrm.dy * tipW / 2))
        path.addLine(to: CGPoint(x: tailP.x - nrm.dx * baseW / 2, y: tailP.y - nrm.dy * baseW / 2))
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: tipP.x - tipW / 2, y: tipP.y - tipW / 2, width: tipW, height: tipW))
        path.addEllipse(in: CGRect(x: tailP.x - baseW / 2, y: tailP.y - baseW / 2, width: baseW, height: baseW))
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
    }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let R = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let small = R < 80

        // Faint disc and rim so the dial reads on busy backgrounds.
        ctx.setFillColor(NSColor(white: 0, alpha: 0.16).cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2))
        ctx.setStrokeColor(style.primary.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(max(1, R * 0.008))
        let rim = R - max(1, R * 0.004)
        ctx.strokeEllipse(in: CGRect(x: c.x - rim, y: c.y - rim, width: rim * 2, height: rim * 2))

        // Ticks.
        ctx.setLineCap(.round)
        let outer = R * 0.93
        for i in 0..<60 {
            let hourTick = i % 5 == 0
            if small && !hourTick { continue }
            let turns = Double(i) / 60
            if hourTick {
                ctx.setStrokeColor(style.primary.cgColor)
                ctx.setLineWidth(max(1.5, R * 0.03))
                ctx.move(to: pt(c, turns, outer))
                ctx.addLine(to: pt(c, turns, outer - R * (i % 15 == 0 ? 0.13 : 0.09)))
            } else {
                ctx.setStrokeColor(style.secondary.withAlphaComponent(0.55).cgColor)
                ctx.setLineWidth(max(1, R * 0.009))
                ctx.move(to: pt(c, turns, outer))
                ctx.addLine(to: pt(c, turns, outer - R * 0.035))
            }
            ctx.strokePath()
        }

        // AM/PM marker.
        if !style.use24h {
            Draw.text(time.isPM ? "PM" : "AM", font: style.font(size: R * 0.1, weight: .semibold),
                      color: style.accent, at: CGPoint(x: c.x, y: c.y - R * 0.42), kern: R * 0.012, in: ctx)
        }

        // Hands.
        let hourTurns = (time.smoothHour.truncatingRemainder(dividingBy: 12)) / 12
        let minTurns = time.smoothMinute / 60
        hand(ctx, c: c, turns: hourTurns, length: R * 0.5, tail: R * 0.06,
             baseW: R * 0.07, tipW: R * 0.035, color: style.primary)
        hand(ctx, c: c, turns: minTurns, length: R * 0.78, tail: R * 0.06,
             baseW: R * 0.055, tipW: R * 0.025, color: style.primary)

        if style.showSeconds {
            let st = time.smoothSecond / 60
            ctx.setStrokeColor(style.accent.cgColor)
            ctx.setLineCap(.round)
            ctx.setLineWidth(max(1, R * 0.012))
            ctx.move(to: pt(c, st, -R * 0.17))
            ctx.addLine(to: pt(c, st, R * 0.86))
            ctx.strokePath()
            let tip = pt(c, st, R * 0.86)
            ctx.setFillColor(style.accent.cgColor)
            let d = R * 0.045
            ctx.fillEllipse(in: CGRect(x: tip.x - d / 2, y: tip.y - d / 2, width: d, height: d))
        }

        // Centre cap.
        let cap = R * 0.075
        ctx.setFillColor(style.primary.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - cap, y: c.y - cap, width: cap * 2, height: cap * 2))
        let hole = R * 0.032
        ctx.setFillColor((style.showSeconds ? style.accent : NSColor(white: 0, alpha: 0.55)).cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - hole, y: c.y - hole, width: hole * 2, height: hole * 2))
    }
}
