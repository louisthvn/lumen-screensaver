import AppKit

/// English letter-grid word clock, 5-minute resolution.
final class WordFace: ClockFace {
    static let descriptor = ClockFaceDescriptor(id: "word", name: "Word Clock", aspect: 1.25, smooth: false) { WordFace() }

    static let grid: [String] = [
        "ITLISASAMPM",
        "ACQUARTERDC",
        "TWENTYFIVEX",
        "HALFBTENFTO",
        "PASTERUNINE",
        "ONESIXTHREE",
        "FOURFIVETWO",
        "EIGHTELEVEN",
        "SEVENTWELVE",
        "TENSEOCLOCK",
    ]
    private static let cols = 11
    private static let rows = 10

    /// A word is (row, first column, length).
    private struct W { let r: Int, c: Int, n: Int }
    private static let IT = W(r: 0, c: 0, n: 2), IS = W(r: 0, c: 3, n: 2)
    private static let AM = W(r: 0, c: 7, n: 2), PM = W(r: 0, c: 9, n: 2)
    private static let A = W(r: 1, c: 0, n: 1), QUARTER = W(r: 1, c: 2, n: 7)
    private static let TWENTY = W(r: 2, c: 0, n: 6), MFIVE = W(r: 2, c: 6, n: 4)
    private static let HALF = W(r: 3, c: 0, n: 4), MTEN = W(r: 3, c: 5, n: 3), TO = W(r: 3, c: 9, n: 2)
    private static let PAST = W(r: 4, c: 0, n: 4)
    private static let OCLOCK = W(r: 9, c: 5, n: 6)
    /// Hour words, index 1...12.
    private static let hourWords: [W] = [
        W(r: 8, c: 5, n: 6),  // 0 unused (twelve)
        W(r: 5, c: 0, n: 3),  // one
        W(r: 6, c: 8, n: 3),  // two
        W(r: 5, c: 6, n: 5),  // three
        W(r: 6, c: 0, n: 4),  // four
        W(r: 6, c: 4, n: 4),  // five
        W(r: 5, c: 3, n: 3),  // six
        W(r: 8, c: 0, n: 5),  // seven
        W(r: 7, c: 0, n: 5),  // eight
        W(r: 4, c: 7, n: 4),  // nine
        W(r: 9, c: 0, n: 3),  // ten
        W(r: 7, c: 5, n: 6),  // eleven
        W(r: 8, c: 5, n: 6),  // twelve
    ]

    /// Words lit for a given 24 h time (5-minute steps, minutes floored).
    private static func lit(hour: Int, minute: Int) -> [W] {
        var out = [IT, IS]
        let step = minute / 5
        var h = hour % 12
        switch step {
        case 0: out.append(OCLOCK)
        case 1: out += [MFIVE, PAST]
        case 2: out += [MTEN, PAST]
        case 3: out += [A, QUARTER, PAST]
        case 4: out += [TWENTY, PAST]
        case 5: out += [TWENTY, MFIVE, PAST]
        case 6: out += [HALF, PAST]
        case 7: out += [TWENTY, MFIVE, TO]
        case 8: out += [TWENTY, TO]
        case 9: out += [A, QUARTER, TO]
        case 10: out += [MTEN, TO]
        default: out += [MFIVE, TO]
        }
        if step >= 7 { h += 1 }
        let hw = h % 12 == 0 ? 12 : h % 12
        out.append(hourWords[hw])
        return out
    }

    /// The phrase as text, for testing.
    static func phrase(hour: Int, minute: Int) -> String {
        lit(hour: hour, minute: minute).map { w in
            String(grid[w.r].dropFirst(w.c).prefix(w.n))
        }.joined(separator: " ")
    }

    func draw(in ctx: CGContext, rect: CGRect, time: ClockTime, style: ClockStyle) {
        let words = WordFace.lit(hour: time.hour, minute: time.minute)
        var on = Set<Int>()
        for w in words { for i in 0..<w.n { on.insert(w.r * WordFace.cols + w.c + i) } }
        var accentCells = Set<Int>()
        if !style.use24h {
            let w = time.isPM ? WordFace.PM : WordFace.AM
            for i in 0..<w.n { accentCells.insert(w.r * WordFace.cols + w.c + i) }
        }

        let cell = min(rect.width / (CGFloat(WordFace.cols) + 1.6), rect.height / (CGFloat(WordFace.rows) + 1.6))
        let gw = cell * CGFloat(WordFace.cols), gh = cell * CGFloat(WordFace.rows)
        let gx = rect.midX - gw / 2, gy = rect.midY - gh / 2
        let font = style.font(size: cell * 0.68, weight: .semibold)
        let dim = style.secondary.withAlphaComponent(cell < 12 ? 0.22 : 0.17)

        for r in 0..<WordFace.rows {
            let row = Array(WordFace.grid[r])
            for c in 0..<WordFace.cols {
                let idx = r * WordFace.cols + c
                let lit = on.contains(idx)
                let acc = accentCells.contains(idx)
                let color = acc ? style.accent : (lit ? style.primary : dim)
                Draw.text(String(row[c]), font: font, color: color,
                          at: CGPoint(x: gx + (CGFloat(c) + 0.5) * cell, y: gy + gh - (CGFloat(r) + 0.5) * cell),
                          in: ctx)
            }
        }

        // Corner dots count the minutes past the 5-minute step.
        let extra = time.minute % 5
        let d = cell * 0.2
        let ox = gw / 2 + cell * 0.75, oy = gh / 2 + cell * 0.75
        let corners = [CGPoint(x: -ox, y: oy), CGPoint(x: ox, y: oy), CGPoint(x: ox, y: -oy), CGPoint(x: -ox, y: -oy)]
        for (i, p) in corners.enumerated() {
            let cx = rect.midX + p.x, cy = rect.midY + p.y
            let r = CGRect(x: cx - d / 2, y: cy - d / 2, width: d, height: d)
            if i < extra {
                ctx.setFillColor(style.accent.cgColor)
                ctx.fillEllipse(in: r)
            } else {
                ctx.setFillColor(dim.cgColor)
                ctx.fillEllipse(in: r)
            }
        }
    }
}
