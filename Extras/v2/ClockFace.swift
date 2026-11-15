import AppKit
import CoreText

/// The moment a face should draw.
struct ClockTime {
    let date: Date
    let hour: Int        // 0…23
    let minute: Int
    let second: Int
    let fraction: Double // 0..<1 within the current second
    let weekday: Int     // 1 = Sunday
    let day: Int
    let month: Int
    let year: Int

    init(date: Date = Date(), timeZone: TimeZone = .current) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.hour, .minute, .second, .nanosecond, .weekday, .day, .month, .year], from: date)
        self.date = date
        hour = c.hour ?? 0
        minute = c.minute ?? 0
        second = c.second ?? 0
        fraction = Double(c.nanosecond ?? 0) / 1_000_000_000
        weekday = c.weekday ?? 1
        day = c.day ?? 1
        month = c.month ?? 1
        year = c.year ?? 2000
    }

    /// 1…12
    var hour12: Int { let h = hour % 12; return h == 0 ? 12 : h }
    var isPM: Bool { hour >= 12 }
    /// Continuous values, for sweeping hands.
    var smoothSecond: Double { Double(second) + fraction }
    var smoothMinute: Double { Double(minute) + smoothSecond / 60 }
    var smoothHour: Double { Double(hour) + smoothMinute / 60 }
}

/// Colours, fonts and user options a face should honour.
struct ClockStyle {
    var primary: NSColor = .white
    var secondary: NSColor = NSColor(white: 1, alpha: 0.62)
    var accent: NSColor = .systemTeal
    var fontStyle: Settings.FontStyle = .rounded
    var use24h = true
    var showSeconds = true

    /// A font in the user's chosen family.
    func font(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let w: NSFont.Weight = fontStyle == .thin ? NSFont.Weight(rawValue: weight.rawValue - 0.25) : weight
        let base = NSFont.systemFont(ofSize: size, weight: w)
        let design: NSFontDescriptor.SystemDesign
        switch fontStyle {
        case .rounded: design = .rounded
        case .mono: design = .monospaced
        case .serif: design = .serif
        case .thin, .system: design = .default
        }
        if let d = base.fontDescriptor.withDesign(design), let f = NSFont(descriptor: d, size: size) { return f }
        return base
    }

    /// Same as `font` but with fixed-width digits, so a ticking number does not jitter.
    func digitFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let f = font(size: size, weight: weight)
        let d = f.fontDescriptor.addingAttributes([
            .featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]]
        ])
        return NSFont(descriptor: d, size: size) ?? f
    }
}

/// A clock face draws itself with Core Graphics into `rect`, in two layers.
/// Coordinates are NOT flipped: origin bottom-left, y grows upward.
///
/// `draw` is the GLASS layer: every shape drawn here becomes a piece of refractive glass on
/// screen (bevelled edge, highlights, shadow, the scene visible through it). Alpha is coverage
/// (keep shapes opaque); the fill colour is the glass's tint. Glass needs area to read: bold
/// shapes and heavy type, never hairlines.
///
/// `drawInk` is the INK layer: ordinary opaque content composited on top of the glass —
/// fine details, small text, hands, progress arcs. The host adds a faint shadow to ink.
protocol ClockFace: AnyObject {
    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle)
    func drawInk(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle)
}

extension ClockFace {
    func drawInk(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {}
}

struct ClockFaceDescriptor {
    let id: String
    let name: String
    /// Width / height of the box the face wants (1 = square, 2.6 = wide digital).
    let aspect: CGFloat
    /// true = redraw ~30×/s (sweeping hands, animations); false = once per second.
    let smooth: Bool
    let make: () -> ClockFace
}

/// Text helpers built on Core Text. All work in unflipped coordinates.
enum Draw {
    private static func line(_ s: String, font: NSFont, color: NSColor, kern: CGFloat) -> CTLine {
        let attr = NSAttributedString(string: s, attributes: [
            .font: font, .foregroundColor: color, .kern: kern,
        ])
        return CTLineCreateWithAttributedString(attr)
    }

    /// Width = advance width; height = the font's cap height (what digits and capitals occupy).
    static func size(_ s: String, font: NSFont, kern: CGFloat = 0) -> CGSize {
        let l = line(s, font: font, color: .white, kern: kern)
        let w = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) - kern
        return CGSize(width: max(w, 0), height: font.capHeight)
    }

    /// Draws one line of text. `anchor` is the unit point of the text's cap-height box
    /// (see `size`) that lands on `point`: (0.5, 0.5) centres it, (0, 0) puts the
    /// baseline-left corner there, (1, 1) the cap-top-right corner.
    @discardableResult
    static func text(_ s: String, font: NSFont, color: NSColor, at point: CGPoint,
                     anchor: CGPoint = CGPoint(x: 0.5, y: 0.5), kern: CGFloat = 0,
                     in ctx: CGContext) -> CGSize {
        let l = line(s, font: font, color: color, kern: kern)
        let sz = size(s, font: font, kern: kern)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: point.x - sz.width * anchor.x, y: point.y - sz.height * anchor.y)
        CTLineDraw(l, ctx)
        ctx.restoreGState()
        return sz
    }

    /// Largest font size (≤ maxSize) at which `sample` is no wider than `width`.
    static func fit(_ sample: String, width: CGFloat, maxSize: CGFloat, kernPerSize: CGFloat = 0,
                    make: (CGFloat) -> NSFont) -> CGFloat {
        let probe: CGFloat = 100
        let w = size(sample, font: make(probe), kern: kernPerSize * probe).width
            + kernPerSize * probe * CGFloat(max(sample.count - 1, 0))
        guard w > 0 else { return maxSize }
        return min(maxSize, probe * width / w)
    }
}
