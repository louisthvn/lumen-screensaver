import SwiftUI

/// Everything a layout needs to typeset the clock.
struct OverlayState: Equatable {
    var theme: Theme = ThemeLibrary.all[0]
    var layout: Theme.Layout = .panelThin
    var ink: Color = .white
    var dark = true
    var use24h = true
    var showSeconds = false
    var showDetails = true
    var city = ""
    var scale: CGFloat = 1
    var glass: Settings.GlassStyle = .regular
    var burnIn: Settings.BurnIn = .standard
}

final class OverlayModel: ObservableObject {
    @Published var state = OverlayState()
}

/// The time, pre-formatted.
private struct Reading {
    let hh: String        // two digits
    let h: String         // no leading zero in 12-hour mode
    let mm: String
    let ss: String
    let ampm: String      // "" in 24-hour mode
    let weekday: String
    let weekdayShort: String
    let monthDay: String  // "NOV 15"
    let numeric: String   // "15.11.2026"
    let sentence: String
    let secondFraction: Double

    init(_ date: Date, use24h: Bool) {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute, .second, .day, .month, .year], from: date)
        let hour = c.hour ?? 0, minute = c.minute ?? 0, second = c.second ?? 0
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        hh = String(format: "%02d", use24h ? hour : h12)
        h = use24h ? String(format: "%02d", hour) : String(h12)
        mm = String(format: "%02d", minute)
        ss = String(format: "%02d", second)
        ampm = use24h ? "" : (hour >= 12 ? "PM" : "AM")
        let f = DateFormatter()
        f.dateFormat = "EEEE"; weekday = f.string(from: date)
        f.dateFormat = "EEE"; weekdayShort = f.string(from: date)
        f.dateFormat = "MMM d"; monthDay = f.string(from: date)
        numeric = String(format: "%02d.%02d.%04d", c.day ?? 1, c.month ?? 1, c.year ?? 2000)
        f.dateFormat = "EEEE, MMMM d"
        let t = use24h ? "\(hh):\(mm)" : "\(h12):\(mm) \(hour >= 12 ? "pm" : "am")"
        sentence = "\(f.string(from: date)) at \(t)"
        secondFraction = Double(second) / 60
    }
}

/// Burn-in protection: where the composition sits, and how big it is, at a given moment.
/// The composition is laid out in a frame inset by `reach`, so it can move without leaving the screen.
private struct Motion {
    var dx: CGFloat = 0
    var dy: CGFloat = 0
    var scale: CGFloat = 1
    var opacity: Double = 1
    var reach: CGFloat = 0

    init(level: Settings.BurnIn, t: TimeInterval, u: CGFloat) {
        switch level {
        case .off:
            break
        case .standard:
            let amp = u * 1.4
            reach = amp
            dx = CGFloat(sin(t / 53)) * amp
            dy = CGFloat(cos(t / 71)) * amp
        case .strong:
            // Continuous wide drift…
            let amp = u * 3.2
            // …plus a new resting spot every two minutes, so strokes never share a centre for long.
            let jump = u * 4.0
            let slot = (t / 120).rounded(.down)
            func rnd(_ k: Double) -> CGFloat {
                let v = sin(slot * 12.9898 + k * 78.233) * 43758.5453
                return CGFloat((v - v.rounded(.down)) * 2 - 1)
            }
            reach = amp + jump
            dx = CGFloat(sin(t / 41)) * amp + rnd(1) * jump
            dy = CGFloat(cos(t / 57)) * amp + rnd(2) * jump
            // …a slow change of size, so edges move as well as centres…
            scale = 1 + 0.045 * CGFloat(sin(t / 97))
            // …and slightly dimmer type, since wear scales with brightness.
            opacity = 0.88
        }
    }
}

struct ThemeOverlay: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        GeometryReader { geo in
            TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down)), by: 1)) { ctx in
                let s = model.state
                let u = min(geo.size.width, geo.size.height * 1.7) / 100 * s.scale
                let r = Reading(ctx.date, use24h: s.use24h)
                let t = ctx.date.timeIntervalSinceReferenceDate
                let m = Motion(level: s.burnIn, t: t, u: u)
                Composition(s: s, r: r, u: u * m.scale)
                    .frame(width: max(geo.size.width - 2 * m.reach, 10), height: max(geo.size.height - 2 * m.reach, 10))
                    .opacity(m.opacity)
                    .offset(x: m.dx, y: m.dy)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .animation(.linear(duration: 1), value: m.dx)
                    .animation(.linear(duration: 1), value: m.scale)
                    .id(s.theme.id + s.layout.rawValue)
                    .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.9), value: model.state.theme.id + model.state.layout.rawValue)
        }
        .environment(\.colorScheme, model.state.dark ? .dark : .light)
        .allowsHitTesting(false)
    }
}

private struct Composition: View {
    let s: OverlayState
    let r: Reading
    let u: CGFloat

    private var glass: Glass { s.glass == .clear ? .clear : .regular }
    private var edge: CGFloat { u * 5 }

    private func sys(_ size: CGFloat, _ weight: Font.Weight, design: Font.Design = .default, width: Font.Width = .standard) -> Font {
        .system(size: size, weight: weight, design: design).width(width)
    }

    private func label(_ text: String, size: CGFloat = 1.25, opacity: Double = 0.85) -> some View {
        Text(text.uppercased())
            .font(sys(u * size, .semibold))
            .tracking(u * size * 0.16)
            .foregroundStyle(s.ink.opacity(opacity))
    }

    private func digits(_ text: String, _ font: Font) -> some View {
        Text(text)
            .font(font)
            .monospacedDigit()
            .foregroundStyle(s.ink)
            .contentTransition(.numericText())
            .animation(.snappy(duration: 0.5), value: text)
            .lineLimit(1)
            .fixedSize()
    }

    private var softShadow: Color { s.dark ? .black.opacity(0.28) : .clear }

    /// Places up to four small captions in the corners.
    private func corners(tl: String? = nil, tr: String? = nil, bl: String? = nil, br: String? = nil) -> some View {
        VStack {
            HStack { if let tl { label(tl) }; Spacer(); if let tr { label(tr) } }
            Spacer()
            HStack { if let bl { label(bl) }; Spacer(); if let br { label(br) } }
        }
        .padding(edge)
        .opacity(s.showDetails ? 1 : 0)
        .shadow(color: softShadow, radius: u * 0.6)
    }

    var body: some View {
        switch s.layout {
        case .panelThin: panelThin
        case .panelBold: panelBold
        case .sentence: sentence
        case .corner: corner
        case .tiles: tiles
        case .outline: outline
        case .strip: strip
        case .giant: giant
        case .plain: plain
        case .poster: poster
        }
    }

    // MARK: Layouts

    private var panelThin: some View {
        ZStack {
            corners(tl: s.showSeconds ? nil : r.monthDay, bl: s.city, br: r.weekday)
            HStack(alignment: .firstTextBaseline, spacing: u * 1.2) {
                digits("\(r.h):\(r.mm)", sys(u * 19, .light))
                if s.showSeconds { digits(r.ss, sys(u * 5, .regular)).opacity(0.7) }
                if !r.ampm.isEmpty { label(r.ampm, size: 1.6) }
            }
            .padding(.horizontal, u * 5.5)
            .padding(.vertical, u * 1.2)
            .glassEffect(glass, in: .rect(cornerRadius: u * 5.5))
        }
    }

    private var panelBold: some View {
        ZStack {
            corners(tl: r.numeric, tr: r.ampm.isEmpty ? nil : r.ampm, bl: s.city, br: r.weekday)
            HStack(alignment: .firstTextBaseline, spacing: u * 1.2) {
                digits("\(r.hh):\(r.mm)", sys(u * 18, .bold, design: .rounded))
                if s.showSeconds { digits(r.ss, sys(u * 5, .bold, design: .rounded)).opacity(0.7) }
            }
            .padding(.horizontal, u * 5)
            .padding(.vertical, u * 1.4)
            .glassEffect(glass, in: .rect(cornerRadius: u * 4.5))
        }
    }

    private var sentence: some View {
        VStack(spacing: u * 1.6) {
            Text(r.sentence + (s.showSeconds ? " and \(Int(r.ss) ?? 0) seconds" : ""))
                .font(.system(size: u * 3.4, weight: .medium, design: .serif))
                .foregroundStyle(s.ink)
                .padding(.horizontal, u * 3.6)
                .padding(.vertical, u * 1.8)
                .glassEffect(glass, in: .capsule)
            if s.showDetails, !s.city.isEmpty { label(s.city, size: 1.1, opacity: 0.6) }
        }
    }

    private var corner: some View {
        VStack(alignment: .trailing) {
            HStack(spacing: u * 3) {
                Spacer()
                if s.showDetails {
                    label(s.city, opacity: 0.55)
                    label(r.monthDay, opacity: 0.55)
                    label(r.weekday, opacity: 0.55)
                }
            }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: u * 0.8) {
                digits("\(r.h):\(r.mm)", sys(u * 9, .regular)).opacity(0.72)
                if s.showSeconds { digits(r.ss, sys(u * 3, .regular)).opacity(0.5) }
                if !r.ampm.isEmpty { label(r.ampm, size: 1.3, opacity: 0.55) }
            }
        }
        .padding(edge * 1.2)
    }

    private func tile(_ text: String) -> some View {
        digits(text, sys(u * 25, .black, width: .compressed))
            .padding(.horizontal, u * 3.2)
            .padding(.vertical, u * 0.2)
            .glassEffect(glass, in: .rect(cornerRadius: u * 3.6))
    }

    private var tiles: some View {
        ZStack {
            corners(bl: s.city, br: "\(r.weekdayShort) \(r.monthDay)")
            GlassEffectContainer(spacing: u * 1.4) {
                HStack(spacing: u * 1.4) {
                    tile(r.hh)
                    tile(r.mm)
                    if s.showSeconds { tile(r.ss).scaleEffect(0.5, anchor: .bottomLeading).frame(width: u * 12, alignment: .leading) }
                }
            }
            if !r.ampm.isEmpty {
                label(r.ampm, size: 1.6).offset(y: -u * 19)
            }
        }
    }

    private var outline: some View {
        ZStack {
            corners(bl: s.city, br: r.weekday)
            ZStack(alignment: .topTrailing) {
                HStack(alignment: .firstTextBaseline, spacing: u * 1) {
                    digits("\(r.hh):\(r.mm)", .custom("DINCondensed-Bold", size: u * 24))
                    if s.showSeconds { digits(r.ss, .custom("DINCondensed-Bold", size: u * 8)).opacity(0.75) }
                }
                .padding(.top, u * 3.6)
                .padding(.horizontal, u * 5)
                .padding(.bottom, u * 0.6)
                label(r.ampm.isEmpty ? r.monthDay : r.ampm, size: 1.1).padding(u * 1.8)
            }
            .overlay(RoundedRectangle(cornerRadius: u * 3.2).strokeBorder(s.ink.opacity(0.45), lineWidth: max(1, u * 0.14)))
            .shadow(color: softShadow, radius: u * 1.2)
        }
    }

    private var strip: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .firstTextBaseline, spacing: u * 1.2) {
                digits("\(r.hh):\(r.mm)", sys(u * 11, .medium, design: .monospaced))
                if s.showSeconds { digits(r.ss, sys(u * 3.4, .medium, design: .monospaced)).opacity(0.6) }
                if !r.ampm.isEmpty { label(r.ampm, size: 1.4) }
                Spacer()
            }
            .shadow(color: softShadow, radius: u * 1.2)
            Spacer()
            if s.showDetails {
                HStack {
                    label("\(r.weekdayShort) — \(r.monthDay)", size: 1.15)
                    Spacer()
                    label(s.city, size: 1.15)
                    Spacer()
                    label(r.numeric, size: 1.15)
                    Spacer()
                    label("\(r.hh):\(r.mm)\(r.ampm.isEmpty ? "" : " " + r.ampm)", size: 1.15)
                }
                .padding(.horizontal, u * 3)
                .padding(.vertical, u * 1.5)
                .glassEffect(glass, in: .capsule)
            }
        }
        .padding(edge)
    }

    private var giant: some View {
        HStack(alignment: .center, spacing: u * 3) {
            VStack(spacing: u * 1.6) {
                digits("\(r.hh) \(r.mm)", sys(u * 21, .heavy, width: .expanded))
                    .shadow(color: softShadow, radius: u * 1.5)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(s.ink.opacity(0.22))
                        Capsule().fill(s.ink.opacity(0.9))
                            .frame(width: max(u * 0.3, g.size.width * r.secondFraction))
                            .animation(.linear(duration: 1), value: r.secondFraction)
                    }
                }
                .frame(height: max(1.5, u * 0.28))
                .opacity(s.showSeconds ? 1 : 0)
            }
            .fixedSize(horizontal: true, vertical: false)
            if s.showDetails {
                VStack(alignment: .leading, spacing: u * 0.9) {
                    label(r.weekday, size: 1.2)
                    label(r.monthDay, size: 1.2, opacity: 0.6)
                    if !r.ampm.isEmpty { label(r.ampm, size: 1.2, opacity: 0.6) }
                    if !s.city.isEmpty { label(s.city, size: 1.2, opacity: 0.6) }
                }
            }
        }
    }

    private var plain: some View {
        VStack(spacing: u * 2.4) {
            HStack(alignment: .firstTextBaseline, spacing: u * 1.2) {
                digits("\(r.h):\(r.mm)", sys(u * 23, .bold, design: .rounded))
                if s.showSeconds { digits(r.ss, sys(u * 6, .bold, design: .rounded)).opacity(0.7) }
                if !r.ampm.isEmpty { label(r.ampm, size: 1.8) }
            }
            .shadow(color: softShadow, radius: u * 1.6, y: u * 0.4)
            if s.showDetails {
                Text("\(r.weekday) · \(r.monthDay)" + (s.city.isEmpty ? "" : " · \(s.city)"))
                    .font(sys(u * 1.9, .semibold, design: .rounded))
                    .foregroundStyle(s.ink)
                    .padding(.horizontal, u * 2.6)
                    .padding(.vertical, u * 1.2)
                    .glassEffect(glass, in: .capsule)
            }
        }
    }

    private var poster: some View {
        VStack(alignment: .leading, spacing: 0) {
            if s.showDetails { label(r.weekday, size: 1.4) }
            HStack(alignment: .firstTextBaseline, spacing: u * 1.2) {
                digits("\(r.h):\(r.mm)", sys(u * 17, .thin))
                if s.showSeconds { digits(r.ss, sys(u * 4.5, .light)).opacity(0.7) }
                if !r.ampm.isEmpty { label(r.ampm, size: 1.5) }
            }
            if s.showDetails {
                label(r.monthDay + (s.city.isEmpty ? "" : "  —  \(s.city)"), size: 1.4, opacity: 0.7)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(edge * 1.3)
        .shadow(color: softShadow, radius: u * 1.2)
    }
}
