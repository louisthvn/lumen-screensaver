import AppKit
import simd

/// Four-colour palette handed to every scene shader.
/// a = darkest background tone, b = primary, c = secondary / brighter, d = highlight.
struct Palette {
    let id: String
    let name: String
    let a: SIMD4<Float>
    let b: SIMD4<Float>
    let c: SIMD4<Float>
    let d: SIMD4<Float>

    init(_ id: String, _ name: String, _ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
        self.id = id
        self.name = name
        self.a = Palette.rgb(a)
        self.b = Palette.rgb(b)
        self.c = Palette.rgb(c)
        self.d = Palette.rgb(d)
    }

    static func rgb(_ hex: UInt32) -> SIMD4<Float> {
        SIMD4(Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255, Float(hex & 0xFF) / 255, 1)
    }

    static func color(_ v: SIMD4<Float>, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: alpha)
    }

    var swatches: [NSColor] { [a, b, c, d].map { Palette.color($0) } }

    static let all: [Palette] = [
        Palette("azure", "Azure", 0x04081C, 0x1D4BFF, 0x4CC9FF, 0xE8D9FF),
        Palette("dusk", "Dusk", 0x0D0620, 0x6A2BFF, 0xFF4F9A, 0xFFC078),
        Palette("mint", "Mint", 0x02110F, 0x0E8F7A, 0x5EF2C2, 0xE6FFD6),
        Palette("peach", "Peach", 0x1A0A0C, 0xF0506E, 0xFF9B6A, 0xFFE3B8),
        Palette("iris", "Iris", 0x0A0822, 0x4B3BFF, 0xB06CFF, 0xFFC9F2),
        Palette("lagoon", "Lagoon", 0x021018, 0x0077B6, 0x2EE6D6, 0xF3FFE0),
        Palette("ember", "Ember", 0x140504, 0xD42A1C, 0xFF8A1F, 0xFFE7B0),
        Palette("rose", "Rosé", 0x16070F, 0xC2417A, 0xFF9CB8, 0xFFEDE6),
        Palette("sand", "Sand", 0x120D08, 0x9C6B3F, 0xE3B98A, 0xFFF3DC),
        Palette("graphite", "Graphite", 0x060608, 0x3A3D48, 0x9AA0B4, 0xF4F5F8),
    ]

    static func named(_ id: String) -> Palette {
        all.first { $0.id == id } ?? all[0]
    }
}
