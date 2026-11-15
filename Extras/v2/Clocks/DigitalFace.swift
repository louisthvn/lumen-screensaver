import AppKit

/// Large glass numerals, lock-screen style, with small seconds and an AM/PM marker.
final class DigitalFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "digital", name: "Digital", aspect: 2.7, smooth: false) { DigitalFace() }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let hour = style.use24h ? time.hour : time.hour12
        let main = String(format: style.use24h ? "%02d:%02d" : "%d:%02d", hour, time.minute)
        let side = style.showSeconds || !style.use24h
        let sideShare: CGFloat = side ? 0.2 : 0
        let weight: NSFont.Weight = .bold

        let mainW = rect.width * (1 - sideShare)
        let size = Draw.fit("00:00", width: mainW, maxSize: rect.height * 1.25) {
            style.digitFont(size: $0, weight: weight)
        }
        let font = style.digitFont(size: size, weight: weight)
        let mainSize = Draw.size(main, font: font)
        let small = style.digitFont(size: size * 0.3, weight: .heavy)
        let sideW = side ? Draw.size("00", font: small).width + size * 0.08 : 0
        let total = mainSize.width + sideW
        let x0 = rect.midX - total / 2
        let base = rect.midY - mainSize.height / 2

        Draw.text(main, font: font, color: style.primary,
                  at: CGPoint(x: x0, y: base), anchor: .zero, in: ctx)
        let sx = x0 + mainSize.width + size * 0.08
        if style.showSeconds {
            Draw.text(String(format: "%02d", time.second), font: small, color: style.primary,
                      at: CGPoint(x: sx, y: base), anchor: .zero, in: ctx)
        }
        if !style.use24h {
            Draw.text(time.isPM ? "PM" : "AM", font: style.font(size: size * 0.2, weight: .heavy),
                      color: style.primary, at: CGPoint(x: sx, y: base + mainSize.height),
                      anchor: CGPoint(x: 0, y: 1), in: ctx)
        }
    }
}
