import Foundation

/// How long the image host keeps an upload before deleting it (#1754): « Sans limite » or one of the intervals the host's own
/// upload form offers (FEAT-022 R2, img3 `/upload`, 2026-12-07). Only these codes are ever sent: the host turns an unknown
/// value into 5 minutes without an error (FEAT-022 W6, `U11`), so a typo would silently expire the image.
public enum RehostRetention: String, Sendable, Hashable, CaseIterable, Identifiable {
    /// No limit: no `expiration` field is sent (every upload before #1754; `expiration_date_gmt` is `null`, `U01`).
    case unlimited = ""
    /// 5 minutes.
    case minutes5 = "PT5M"
    /// 15 minutes.
    case minutes15 = "PT15M"
    /// 30 minutes.
    case minutes30 = "PT30M"
    /// 1 hour.
    case hour1 = "PT1H"
    /// 3 hours.
    case hours3 = "PT3H"
    /// 6 hours.
    case hours6 = "PT6H"
    /// 12 hours.
    case hours12 = "PT12H"
    /// 1 day.
    case day1 = "P1D"
    /// 2 days.
    case days2 = "P2D"
    /// 3 days.
    case days3 = "P3D"
    /// 4 days.
    case days4 = "P4D"
    /// 5 days.
    case days5 = "P5D"
    /// 6 days.
    case days6 = "P6D"
    /// 1 week.
    case week1 = "P1W"
    /// 2 weeks.
    case weeks2 = "P2W"
    /// 3 weeks.
    case weeks3 = "P3W"
    /// 1 month.
    case month1 = "P1M"
    /// 2 months.
    case months2 = "P2M"
    /// 3 months.
    case months3 = "P3M"
    /// 4 months.
    case months4 = "P4M"
    /// 5 months.
    case months5 = "P5M"
    /// 6 months.
    case months6 = "P6M"
    /// 1 year (the longest: `P2Y` comes back as 1 year, W6).
    case year1 = "P1Y"

    /// The case itself.
    public var id: Self { self }

    /// The host's code for the `expiration` field (ISO 8601 interval), nil for « Sans limite ».
    public var code: String? { self == .unlimited ? nil : rawValue }

    /// The value of a stored code, nil for an absent, empty or unknown one.
    public init?(code: String?) {
        guard let code, !code.isEmpty, let retention = Self(rawValue: code) else { return nil }
        self = retention
    }

    /// The amount and the unit of the interval; nil for « Sans limite ».
    private var amount: (count: Int, unit: Unit)? {
        switch self {
        case .unlimited: nil
        case .minutes5: (5, .minute)
        case .minutes15: (15, .minute)
        case .minutes30: (30, .minute)
        case .hour1: (1, .hour)
        case .hours3: (3, .hour)
        case .hours6: (6, .hour)
        case .hours12: (12, .hour)
        case .day1: (1, .day)
        case .days2: (2, .day)
        case .days3: (3, .day)
        case .days4: (4, .day)
        case .days5: (5, .day)
        case .days6: (6, .day)
        case .week1: (1, .week)
        case .weeks2: (2, .week)
        case .weeks3: (3, .week)
        case .month1: (1, .month)
        case .months2: (2, .month)
        case .months3: (3, .month)
        case .months4: (4, .month)
        case .months5: (5, .month)
        case .months6: (6, .month)
        case .year1: (1, .year)
        }
    }

    private enum Unit {
        case minute, hour, day, week, month, year
    }

    /// The French label of the picker: « Sans limite », « 5 minutes », « 1 semaine », « 6 mois »…
    public var label: String {
        guard let (count, unit) = amount else { return "Sans limite" }
        let plural = count > 1
        let word = switch unit {
        case .minute: plural ? "minutes" : "minute"
        case .hour: plural ? "heures" : "heure"
        case .day: plural ? "jours" : "jour"
        case .week: plural ? "semaines" : "semaine"
        case .month: "mois"
        case .year: plural ? "ans" : "an"
        }
        return "\(count) \(word)"
    }

    /// The short form of the upload history's « restant / durée » (« 5 min », « 1 h », « 7 j », « 3 mois », « 1 an »);
    /// weeks are written in days, as the remaining time is. Nil for « Sans limite ».
    public var shortLabel: String? {
        guard let (count, unit) = amount else { return nil }
        return switch unit {
        case .minute: "\(count) min"
        case .hour: "\(count) h"
        case .day: "\(count) j"
        case .week: "\(count * 7) j"
        case .month: "\(count) mois"
        case .year: "\(count) an"
        }
    }

    /// When an upload made at `start` expires, by the calendar (UTC, Gregorian): the fallback when the host's answer carries
    /// no `expiration_date_gmt`. Nil for « Sans limite ».
    public func expiry(after start: Date) -> Date? {
        guard let (count, unit) = amount else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        let component: Calendar.Component = switch unit {
        case .minute: .minute
        case .hour: .hour
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
        return calendar.date(byAdding: component, value: count, to: start)
    }
}
