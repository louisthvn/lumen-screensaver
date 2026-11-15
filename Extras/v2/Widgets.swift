import AppKit
import IOKit.ps

/// Text lines shown next to the clock: date, world clocks, battery, message / quote.
enum Widgets {
    struct Line: Equatable {
        enum Role { case title, body, quiet }
        let text: String
        let role: Role
    }

    private static var batteryCache: (at: Date, value: (percent: Int, charging: Bool)?)?

    static func battery() -> (percent: Int, charging: Bool)? {
        if let c = batteryCache, Date().timeIntervalSince(c.at) < 30 { return c.value }
        var result: (percent: Int, charging: Bool)?
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            for src in list {
                guard let d = IOPSGetPowerSourceDescription(blob, src)?.takeUnretainedValue() as? [String: Any],
                      let cur = d[kIOPSCurrentCapacityKey] as? Int,
                      let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
                let state = d[kIOPSPowerSourceStateKey] as? String
                result = (Int((Double(cur) / Double(max) * 100).rounded()), state == kIOPSACPowerValue)
                break
            }
        }
        batteryCache = (Date(), result)
        return result
    }

    static let quotes: [String] = [
        "The days are long, but the years are short.",
        "Simplicity is the ultimate sophistication.",
        "Well begun is half done. — Aristotle",
        "No wind favours the ship without a destination. — Seneca",
        "The obstacle is the way. — Marcus Aurelius",
        "What we think, we become.",
        "Hurry slowly. — Augustus",
        "Fortune favours the bold. — Virgil",
        "Little by little, one travels far.",
        "Begin; to begin is half the work. — Ausonius",
        "Waste no more time arguing what a good person should be. Be one. — Marcus Aurelius",
        "It is not that we have a short time to live, but that we waste much of it. — Seneca",
        "Knowing yourself is the beginning of all wisdom. — Aristotle",
        "The journey of a thousand miles begins with a single step. — Laozi",
        "Nature does not hurry, yet everything is accomplished. — Laozi",
        "He who has a why can bear almost any how. — Nietzsche",
        "Dwell on the beauty of life. — Marcus Aurelius",
        "Rest is not idleness.",
        "Make each day your masterpiece.",
        "Luck is what happens when preparation meets opportunity. — Seneca",
        "Stay curious.",
        "One thing at a time.",
        "Breathe. You are exactly where you need to be.",
        "Done is better than perfect.",
    ]

    static func lines(settings s: Settings, now: Date) -> [Line] {
        var out: [Line] = []
        if s.showDate {
            let f = DateFormatter()
            f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
            out.append(Line(text: f.string(from: now), role: .title))
        }
        if s.showWorldClocks {
            let parts: [String] = s.worldCities.prefix(4).compactMap { id in
                guard let tz = TimeZone(identifier: id) else { return nil }
                let t = ClockTime(date: now, timeZone: tz)
                let time = s.use24h
                    ? String(format: "%02d:%02d", t.hour, t.minute)
                    : String(format: "%d:%02d %@", t.hour12, t.minute, t.isPM ? "PM" : "AM")
                return "\(WorldCities.name(for: id)) \(time)"
            }
            if !parts.isEmpty { out.append(Line(text: parts.joined(separator: "   ·   "), role: .body)) }
        }
        if s.showBattery, let b = battery() {
            out.append(Line(text: (b.charging ? "⚡︎ " : "") + "Battery \(b.percent)%", role: .body))
        }
        let msg = s.message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !msg.isEmpty {
            out.append(Line(text: msg, role: .quiet))
        } else if s.showQuote {
            let i = Int(now.timeIntervalSince1970 / 300) % quotes.count
            out.append(Line(text: quotes[i], role: .quiet))
        }
        return out
    }
}
