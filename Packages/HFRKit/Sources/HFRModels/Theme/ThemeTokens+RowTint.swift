import Foundation

/// The tinted rows of a list (#1659): a flagged or super-favourite topic row, and an unread conversation, carry the app's
/// `RowTint`, a few percent of a system colour over the row (#570, #803). The table look's info line and counters, and the row's
/// own text, sit on it, so the contrast rules check them on every tinted row a variant can show.
extension ThemeTokens {
    /// One tint the app draws behind a row: the system colour in light and dark, and its weight (`TopicRowCues.Accent.weight`).
    public struct RowTintColor: Sendable, Hashable {
        /// The colour in the light appearance.
        public let light: ThemeRGB
        /// The colour in the dark appearance.
        public let dark: ThemeRGB
        /// The share of `RowTint`'s strength it is drawn at.
        public let weight: Double
    }

    /// The app's system row tints: the super favourite's orange at full strength, the yellow, blue and red flags at 0.6
    /// (`TopicRowCues.Accent`), behind a topic row, the only row that draws `meta` and `counter`. The values are iOS's system
    /// colours, which the app's tests compare with `UIColor`.
    public static let rowTints: [RowTintColor] = [
        RowTintColor(light: ThemeRGB(red: 255, green: 141, blue: 40), dark: ThemeRGB(red: 255, green: 146, blue: 48), weight: 1),
        RowTintColor(light: ThemeRGB(red: 255, green: 204, blue: 0), dark: ThemeRGB(red: 255, green: 214, blue: 0), weight: 0.6),
        RowTintColor(light: ThemeRGB(red: 0, green: 136, blue: 255), dark: ThemeRGB(red: 0, green: 145, blue: 255), weight: 0.6),
        RowTintColor(light: ThemeRGB(red: 255, green: 56, blue: 60), dark: ThemeRGB(red: 255, green: 66, blue: 69), weight: 0.6)
    ]

    /// `RowTint.strength` at weight 1, without and with Increase Contrast: 10 % and 18 % in light, 16 % and 24 % in dark.
    public static func rowTintStrengths(inLight: Bool) -> [Double] { inLight ? [0.10, 0.18] : [0.16, 0.24] }

    /// Every background a tinted topic row can show (`tintedRow`): each tint at each strength over `surface`, `alternateCell` and
    /// `selection` (a selected row keeps its pill, #1073).
    func tintedRows(inLight: Bool) -> [ThemeRGB] {
        let tints: [(color: ThemeRGB, weight: Double)] = Self.rowTints.map { (inLight ? $0.light : $0.dark, $0.weight) }
        return [surface, resolvedAlternateCell, selection].flatMap { base in
            tints.flatMap { tint in
                Self.rowTintStrengths(inLight: inLight).map { base.mixed(with: tint.color, amount: $0 * tint.weight) }
            }
        }
    }

    /// A `tintedRow` rule is checked for a `meta` or `counter` the theme defines: the table look draws them on a topic row,
    /// under its pill. A theme without them draws `textSecondary` there, whose pill contrast is not a rule yet (#1665).
    func tintedRowRuleApplies(_ rule: ContrastRule) -> Bool {
        switch (rule.background, rule.foreground) {
        case ("tintedRow", "meta"): meta != nil
        case ("tintedRow", "counter"): counter != nil
        default: true
        }
    }

    /// The backgrounds a rule's background name stands for: every tinted row for `tintedRow`, else the one colour.
    func backgrounds(named name: String, inLight: Bool) -> [ThemeRGB]? {
        name == "tintedRow" ? tintedRows(inLight: inLight) : color(named: name, inLight: inLight).map { [$0] }
    }
}
