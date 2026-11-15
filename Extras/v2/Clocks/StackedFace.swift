import AppKit

/// Editorial typography: heavy hours over thin minutes, a small tracked caption, optional seconds line.
final class StackedFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "stacked", name: "Stacked", aspect: 0.95, smooth: false) { StackedFace() }

    private static let days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    private static let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let hour = style.use24h ? time.hour : time.hour12
        let hs = String(format: "%02d", hour)
        let ms = String(format: "%02d", time.minute)

        let hW: NSFont.Weight = .black, mW: NSFont.Weight = .thin
        let capRatio = style.digitFont(size: 100, weight: hW).capHeight / 100
        let captionH = rect.height * 0.065
        let gap = rect.height * 0.045
        let lineBlock = style.showSeconds ? rect.height * 0.035 : 0     // progress line + spacing
        let avail = rect.height - captionH - gap * 3 - lineBlock
        let byH = avail / (2 * capRatio)
        let byW = Draw.fit("00", width: rect.width, maxSize: byH) { style.digitFont(size: $0, weight: hW) }
        let size = min(byH, byW)
        let hf = style.digitFont(size: size, weight: hW)
        let mf = style.digitFont(size: size, weight: mW)
        let hSize = Draw.size(hs, font: hf)
        let mSize = Draw.size(ms, font: mf)
        let blockW = max(hSize.width, mSize.width)
        let cap = hSize.height

        let total = cap * 2 + gap + gap + lineBlock + captionH
        let top = rect.midY + total / 2
        let left = rect.midX - blockW / 2

        // Hours (top), minutes beneath.
        let hBase = top - cap
        Draw.text(hs, font: hf, color: style.primary, at: CGPoint(x: left, y: hBase), anchor: .zero, in: ctx)
        let mBase = hBase - gap - cap
        Draw.text(ms, font: mf, color: style.accent, at: CGPoint(x: left, y: mBase), anchor: .zero, in: ctx)

        // Seconds line.
        let y = mBase - gap
        if style.showSeconds {
            let lh = max(1.5, rect.height * 0.008)
            let ly = y - lh
            ctx.setFillColor(style.primary.withAlphaComponent(0.2).cgColor)
            ctx.fill(CGRect(x: left, y: ly, width: blockW, height: lh))
            ctx.setFillColor(style.primary.cgColor)
            let progress = CGFloat(time.smoothSecond / 60)
            ctx.fill(CGRect(x: left, y: ly, width: blockW * progress, height: lh))
        }

        // Caption.
        var caption = "\(StackedFace.days[(time.weekday - 1) % 7]) \(time.day) \(StackedFace.months[(time.month - 1) % 12])"
        if !style.use24h { caption += "  \(time.isPM ? "PM" : "AM")" }
        let kernPer: CGFloat = 0.32
        let capSize = Draw.fit(caption, width: blockW, maxSize: captionH / (style.font(size: 100, weight: .medium).capHeight / 100),
                               kernPerSize: kernPer) { style.font(size: $0, weight: .medium) }
        let cf = style.font(size: capSize, weight: .medium)
        let cw = Draw.size(caption, font: cf, kern: kernPer * capSize).width
        // Justify to the block width by widening the tracking if there is room.
        let extra = caption.count > 1 ? max(0, (blockW - cw) / CGFloat(caption.count - 1)) : 0
        Draw.text(caption, font: cf, color: style.secondary, at: CGPoint(x: left, y: top - total),
                  anchor: .zero, kern: kernPer * capSize + min(extra, capSize * 0.25), in: ctx)
    }
}
