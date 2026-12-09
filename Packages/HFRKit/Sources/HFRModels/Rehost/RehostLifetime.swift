import Foundation

/// What is left of an uploaded image's life on the host (#1754): the upload history shows « Sans limite », « Expirée », or a bar
/// with « restant / durée ».
public enum RehostLifetime: Sendable, Hashable {
    /// No expiry date: the host keeps the image (every upload made without a limit).
    case unlimited
    /// The expiry date has passed: the host has deleted the image (FEAT-022 W1: 404 a few minutes after it).
    case expired
    /// Time is left: `fraction` of the whole life (0 < fraction ≤ 1), `remaining` and `total` in seconds, and the labels.
    case remaining(fraction: Double, remaining: TimeInterval, total: TimeInterval, remainingLabel: String, totalLabel: String)

    /// The state of an upload made at `uploadedAt` that expires at `expiresAt`, seen at `now`. The whole life runs from the
    /// upload to the expiry; its label is the retention chosen (« 7 j ») when known, else the measured span. A device clock
    /// behind the upload date counts the whole life as left.
    public init(uploadedAt: Date, expiresAt: Date?, retention: RehostRetention?, now: Date) {
        guard let expiresAt else {
            self = .unlimited
            return
        }
        let remaining = expiresAt.timeIntervalSince(now)
        guard remaining > 0 else {
            self = .expired
            return
        }
        let total = max(expiresAt.timeIntervalSince(uploadedAt), remaining)
        self = .remaining(
            fraction: min(1, remaining / total), remaining: remaining, total: total,
            remainingLabel: Self.shortDuration(remaining),
            totalLabel: retention?.shortLabel ?? Self.shortDuration(total)
        )
    }

    /// The text of the history row: « Sans limite », « Expirée » or « 3 j / 7 j ».
    public var text: String {
        switch self {
        case .unlimited: "Sans limite"
        case .expired: "Expirée"
        case let .remaining(_, _, _, remainingLabel, totalLabel): "\(remainingLabel) / \(totalLabel)"
        }
    }

    /// A span in its largest whole unit, rounded down, as the history writes it: « 1 an », « 5 mois », « 12 j », « 3 h »,
    /// « 7 min ». Months count 30 days and years 365. Under a minute: « 1 min », the image is still there.
    public static func shortDuration(_ seconds: TimeInterval) -> String {
        let minute = 60.0, hour = 3_600.0, day = 86_400.0
        let units: [(size: Double, suffix: String)] = [
            (365 * day, " an"), (30 * day, " mois"), (day, " j"), (hour, " h"), (minute, " min")
        ]
        for unit in units where seconds >= unit.size {
            return "\(Int((seconds / unit.size).rounded(.down)))\(unit.suffix)"
        }
        return "1 min"
    }
}
