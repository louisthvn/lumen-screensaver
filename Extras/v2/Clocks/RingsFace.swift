import AppKit

/// Concentric progress arcs: hours outside, minutes, then seconds, with the time in the middle.
final class RingsFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "rings", name: "Rings", aspect: 1, smooth: true) { RingsFace() }

    private func ring(_ ctx: CGContext, c: CGPoint, r: CGFloat, width: CGFloat, progress: Double,
                      color: NSColor, track: NSColor) {
        ctx.setLineCap(.round)
        ctx.setLineWidth(width)
        ctx.setStrokeColor(track.cgColor)
        ctx.addArc(center: c, radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        let p = min(max(progress, 0.0005), 1)
        ctx.setStrokeColor(color.cgColor)
        ctx.addArc(center: c, radius: r, startAngle: .pi / 2, endAngle: .pi / 2 - CGFloat(p) * 2 * .pi, clockwise: true)
        ctx.strokePath()
    }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let R = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let lw = R * 0.1
        let pitch = lw * 1.55
        let r1 = R - lw / 2
        let r2 = r1 - pitch
        let r3 = r2 - pitch
        let track = style.primary.withAlphaComponent(0.14)

        let hourSpan: Double = style.use24h ? 24 : 12
        let hp = (style.use24h ? time.smoothHour : time.smoothHour.truncatingRemainder(dividingBy: 12)) / hourSpan
        ring(ctx, c: c, r: r1, width: lw, progress: hp, color: style.primary, track: track)
        ring(ctx, c: c, r: r2, width: lw, progress: time.smoothMinute / 60, color: style.secondary.withAlphaComponent(0.9), track: track)
        let innerEdge: CGFloat
        if style.showSeconds {
            ring(ctx, c: c, r: r3, width: lw, progress: time.smoothSecond / 60, color: style.accent, track: track)
            innerEdge = r3 - lw / 2
        } else {
            innerEdge = r2 - lw / 2
        }

        // Digital time in the middle.
        let hour = style.use24h ? time.hour : time.hour12
        let text = String(format: style.use24h ? "%02d:%02d" : "%d:%02d", hour, time.minute)
        let avail = innerEdge * 1.5
        let size = Draw.fit("00:00", width: avail, maxSize: R * 0.5) { style.digitFont(size: $0, weight: .light) }
        let font = style.digitFont(size: size, weight: .light)
        let shift = style.use24h ? 0 : size * 0.12
        Draw.text(text, font: font, color: style.primary, at: CGPoint(x: c.x, y: c.y + shift), in: ctx)
        if !style.use24h {
            Draw.text(time.isPM ? "PM" : "AM", font: style.font(size: size * 0.26, weight: .semibold),
                      color: style.accent, at: CGPoint(x: c.x, y: c.y - size * 0.5), kern: size * 0.03, in: ctx)
        }
    }
}
