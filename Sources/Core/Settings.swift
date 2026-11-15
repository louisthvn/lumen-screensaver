import Foundation

/// All user-facing options. Backed by any UserDefaults (ScreenSaverDefaults in the
/// saver, UserDefaults.standard in the companion app). Every write posts `didChange`.
final class Settings {
    static let didChange = Notification.Name("LumenSettingsDidChange")

    enum Rotation: String, CaseIterable, Identifiable {
        case off, sequential, shuffle
        var id: String { rawValue }
        var title: String {
            switch self {
            case .off: return "Stay on one theme"
            case .sequential: return "Cycle in order"
            case .shuffle: return "Shuffle"
            }
        }
    }

    enum Quality: Int, CaseIterable, Identifiable {
        case low = 0, balanced = 1, high = 2
        var id: Int { rawValue }
        var title: String { ["Battery saver", "Balanced", "Full resolution"][rawValue] }
    }

    enum GlassStyle: String, CaseIterable, Identifiable {
        case regular, clear
        var id: String { rawValue }
        var title: String { self == .regular ? "Regular" : "Clear" }
    }

    enum BurnIn: String, CaseIterable, Identifiable {
        case off, standard, strong
        var id: String { rawValue }
        var title: String {
            switch self {
            case .off: return "Off"
            case .standard: return "Standard"
            case .strong: return "Strong"
            }
        }
    }

    static let factory: [String: Any] = [
        "themeID": "meridian",
        "rotation": Rotation.off.rawValue,
        "rotationMinutes": 5.0,
        "disabledThemes": [String](),
        "speed": 1.0,
        "intensity": 0.7,
        "grain": 1.0,
        "brightness": 1.0,
        "nightDim": false,
        "quality": Quality.balanced.rawValue,
        "fps": 60,
        "use24h": true,
        "showSeconds": false,
        "showDetails": true,
        "city": "",
        "clockScale": 1.0,
        "glass": GlassStyle.regular.rawValue,
        "burnIn": BurnIn.standard.rawValue,
    ]

    let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        defaults.register(defaults: Settings.factory)
    }

    private func put(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        defaults.synchronize()
        NotificationCenter.default.post(name: Settings.didChange, object: self)
    }

    func reset() {
        for key in Settings.factory.keys { defaults.removeObject(forKey: key) }
        for t in ThemeLibrary.all {
            defaults.removeObject(forKey: "colorway." + t.id)
            defaults.removeObject(forKey: "layout." + t.id)
        }
        defaults.synchronize()
        NotificationCenter.default.post(name: Settings.didChange, object: self)
    }

    // MARK: Themes

    var themeID: String {
        get { defaults.string(forKey: "themeID") ?? "meridian" }
        set { put(newValue, "themeID") }
    }
    var rotation: Rotation {
        get { Rotation(rawValue: defaults.string(forKey: "rotation") ?? "") ?? .off }
        set { put(newValue.rawValue, "rotation") }
    }
    /// Minutes between theme changes when rotation is on.
    var rotationMinutes: Double {
        get { min(max(defaults.double(forKey: "rotationMinutes"), 0.25), 120) }
        set { put(newValue, "rotationMinutes") }
    }
    /// Theme ids excluded from rotation.
    var disabledThemes: [String] {
        get { defaults.stringArray(forKey: "disabledThemes") ?? [] }
        set { put(newValue, "disabledThemes") }
    }
    /// Index of the colourway chosen for a theme.
    func colorway(for themeID: String) -> Int { defaults.integer(forKey: "colorway." + themeID) }
    func setColorway(_ index: Int, for themeID: String) { put(index, "colorway." + themeID) }
    /// Clock style chosen for a theme; nil = the theme's own.
    func layoutOverride(for themeID: String) -> Theme.Layout? {
        defaults.string(forKey: "layout." + themeID).flatMap { Theme.Layout(rawValue: $0) }
    }
    func setLayoutOverride(_ layout: Theme.Layout?, for themeID: String) { put(layout?.rawValue, "layout." + themeID) }
    func layout(for theme: Theme) -> Theme.Layout { layoutOverride(for: theme.id) ?? theme.layout }

    // MARK: Picture

    var speed: Double {
        get { min(max(defaults.double(forKey: "speed"), 0.05), 4) }
        set { put(newValue, "speed") }
    }
    var intensity: Double {
        get { min(max(defaults.double(forKey: "intensity"), 0), 1) }
        set { put(newValue, "intensity") }
    }
    /// Multiplier on each artwork's own grain, 0 … 1.6.
    var grain: Double {
        get { min(max(defaults.double(forKey: "grain"), 0), 2) }
        set { put(newValue, "grain") }
    }
    var brightness: Double {
        get { min(max(defaults.double(forKey: "brightness"), 0.1), 1) }
        set { put(newValue, "brightness") }
    }
    /// Dim the whole picture between 22:00 and 07:00.
    var nightDim: Bool {
        get { defaults.bool(forKey: "nightDim") }
        set { put(newValue, "nightDim") }
    }
    var quality: Quality {
        get { Quality(rawValue: defaults.integer(forKey: "quality")) ?? .balanced }
        set { put(newValue.rawValue, "quality") }
    }
    var fps: Int {
        get { defaults.integer(forKey: "fps") == 30 ? 30 : 60 }
        set { put(newValue, "fps") }
    }

    // MARK: Clock

    var use24h: Bool {
        get { defaults.bool(forKey: "use24h") }
        set { put(newValue, "use24h") }
    }
    var showSeconds: Bool {
        get { defaults.bool(forKey: "showSeconds") }
        set { put(newValue, "showSeconds") }
    }
    /// Small labels around the clock: weekday, date, city.
    var showDetails: Bool {
        get { defaults.bool(forKey: "showDetails") }
        set { put(newValue, "showDetails") }
    }
    /// City label; empty = derive from the system time zone.
    var city: String {
        get { defaults.string(forKey: "city") ?? "" }
        set { put(newValue, "city") }
    }
    var resolvedCity: String {
        let c = city.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { return c }
        return TimeZone.current.identifier.split(separator: "/").last
            .map { $0.replacingOccurrences(of: "_", with: " ") } ?? ""
    }
    /// 0.6 … 1.4
    var clockScale: Double {
        get { min(max(defaults.double(forKey: "clockScale"), 0.5), 1.6) }
        set { put(newValue, "clockScale") }
    }
    var glass: GlassStyle {
        get { GlassStyle(rawValue: defaults.string(forKey: "glass") ?? "") ?? .regular }
        set { put(newValue.rawValue, "glass") }
    }
    /// Burn-in protection for OLED / mini-LED panels.
    /// standard: the clock drifts a little, continuously.
    /// strong: a much wider drift, a jump to a new spot every couple of minutes, a slow change
    /// of size, and slightly dimmer type.
    var burnIn: BurnIn {
        get {
            if let raw = defaults.string(forKey: "burnIn"), let v = BurnIn(rawValue: raw) { return v }
            return .standard
        }
        set { put(newValue.rawValue, "burnIn") }
    }
}
