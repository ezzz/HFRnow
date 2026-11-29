import SwiftUI

/// The gap of a Réglages row between its trailing control and its ⓘ (#1457): Réglages › Expérimental's, which the operator chose
/// (2026-11-28) for every ⓘ row.
enum SettingsInfoRowMetrics {
    static let gap: CGFloat = 12
}

/// A Réglages row with a trailing control (a switch, a picker) and an ⓘ after it, one layout for every such row (#1457, the
/// duplicates class of #836): `SettingsInfoRowGapRenderedTests` measures the rendered gap of each.
struct SettingsInfoRow<Control: View, Info: View>: View {
    @ViewBuilder let control: () -> Control
    @ViewBuilder let info: () -> Info

    var body: some View {
        HStack(spacing: SettingsInfoRowMetrics.gap) {
            // The control takes the row's width, so the ⓘ sits in the trailing column on every row: a menu picker would
            // otherwise wrap its value under its label and leave the ⓘ mid-row (« Bouton + » on a 402 pt iPhone).
            control()
                .frame(maxWidth: .infinity, alignment: .leading)
            info()
        }
    }
}

extension SettingsInfoRow {
    /// A row whose ⓘ opens `bubble` in the info bubble; `infoLabel` is the ⓘ's accessibility label.
    init<Bubble: View>(
        infoLabel: String, @ViewBuilder control: @escaping () -> Control, @ViewBuilder bubble: @escaping () -> Bubble
    ) where Info == InfoBubbleButton<Bubble> {
        self.control = control
        self.info = { InfoBubbleButton(label: infoLabel, bubble: bubble) }
    }
}
