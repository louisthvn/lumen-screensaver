import Foundation

/// A theme is one complete composition: an artwork plus the way the clock is typeset over it.
struct Theme: Identifiable, Equatable {
    enum Layout: String, CaseIterable, Identifiable {
        case panelThin     // light numerals on a glass panel, labels in the corners
        case panelBold     // heavy rounded numerals on a glass panel
        case sentence      // the time written out as a serif sentence
        case corner        // small time tucked in a corner, lots of air
        case tiles         // hours and minutes on two glass tiles, tall condensed digits
        case outline       // condensed digits inside a hairline frame
        case strip         // a typeset information strip along the bottom
        case giant         // very large wide digits with a seconds hairline
        case plain         // big friendly numerals straight on the artwork, glass date pill
        case poster        // editorial: thin time top-left with stacked captions

        var id: String { rawValue }
        var title: String {
            switch self {
            case .panelThin: return "Glass panel, light"
            case .panelBold: return "Glass panel, bold"
            case .sentence: return "Sentence"
            case .corner: return "Corner"
            case .tiles: return "Glass tiles"
            case .outline: return "Framed, condensed"
            case .strip: return "Information strip"
            case .giant: return "Giant"
            case .plain: return "Rounded, no panel"
            case .poster: return "Poster"
            }
        }
    }

    let id: String
    let name: String
    /// Artwork id (Resources/Scenes/<scene>.msl).
    let scene: String
    let layout: Layout

    static func == (a: Theme, b: Theme) -> Bool { a.id == b.id }

    var artwork: SceneDescriptor? {
        SceneLibrary.scene(id: scene) ?? SceneLibrary.scene(id: "bloom") ?? SceneLibrary.all.first
    }
}

enum ThemeLibrary {
    static let all: [Theme] = [
        Theme(id: "meridian", name: "Meridian", scene: "swirl", layout: .panelThin),
        Theme(id: "atelier", name: "Atelier", scene: "strokes", layout: .sentence),
        Theme(id: "spectra", name: "Spectra", scene: "holo", layout: .panelBold),
        Theme(id: "drift", name: "Drift", scene: "ribbon", layout: .corner),
        Theme(id: "marble", name: "Marble", scene: "marble", layout: .tiles),
        Theme(id: "furnace", name: "Furnace", scene: "contour", layout: .outline),
        Theme(id: "press", name: "Press", scene: "halftone", layout: .strip),
        Theme(id: "cobalt", name: "Cobalt", scene: "glow", layout: .giant),
        Theme(id: "dusk", name: "Dusk", scene: "bloom", layout: .plain),
        Theme(id: "dunes", name: "Dunes", scene: "dunes", layout: .poster),
        Theme(id: "prism", name: "Prism", scene: "prism", layout: .panelThin),
        Theme(id: "mercury", name: "Mercury", scene: "chrome", layout: .tiles),
        Theme(id: "contours", name: "Contours", scene: "isolines", layout: .panelBold),
    ]

    static func theme(id: String) -> Theme { all.first { $0.id == id } ?? all[0] }
}
