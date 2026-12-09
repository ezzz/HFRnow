import SwiftUI

/// The gap of a Réglages row between its trailing control and its ⓘ (#1457): Réglages › Expérimental's, which the operator chose
/// (2026-11-28) for every ⓘ row.
enum SettingsInfoRowMetrics {
    static let gap: CGFloat = 12
    /// The space between the row and its explanation.
    static let explanationSpacing: CGFloat = 6
}

/// A Réglages row with a trailing control (a switch, a picker) and an ⓘ after it. A tap on the ⓘ shows the explanation under the row,
/// at the row's full width, and a second tap hides it: the one ⓘ of every Réglages row and of Réglages › Expérimental (#1495, operator
/// decision of 2026-11-29: Expérimental is the target; the bubble and sheet of #1062 and #1181 are gone).
///
/// The ⓘ is a button labelled `infoLabel`, filled while the explanation shows, and VoiceOver reads it as expanded or collapsed.
struct SettingsInfoRow<Control: View, Explanation: View>: View {
    let infoLabel: String
    @ViewBuilder let control: () -> Control
    @ViewBuilder let explanation: () -> Explanation
    @State private var isExplained: Bool

    /// `isExplained` starts the row with its explanation shown (hosted tests and screenshots cannot tap).
    init(
        infoLabel: String, isExplained: Bool = false, @ViewBuilder control: @escaping () -> Control,
        @ViewBuilder explanation: @escaping () -> Explanation
    ) {
        self.infoLabel = infoLabel
        self.control = control
        self.explanation = explanation
        _isExplained = State(initialValue: isExplained)
    }

    /// What VoiceOver reads after the ⓘ's label.
    static func accessibilityValue(isExplained: Bool) -> String { isExplained ? "Développée" : "Réduite" }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsInfoRowMetrics.explanationSpacing) {
            HStack(spacing: SettingsInfoRowMetrics.gap) {
                // The control takes the row's width, so the ⓘ sits in the trailing column on every row: a menu picker would
                // otherwise wrap its value under its label and leave the ⓘ mid-row (« Bouton + » on a 402 pt iPhone).
                control()
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(infoLabel, systemImage: isExplained ? "info.circle.fill" : "info.circle") {
                    withAnimation { isExplained.toggle() }
                }
                .labelStyle(.iconOnly)
                // A Form row with two controls: without it, a tap anywhere in the row would also press this button.
                .buttonStyle(.borderless)
                .accessibilityValue(Self.accessibilityValue(isExplained: isExplained))
            }
            if isExplained {
                explanation()
                    .scaledFont(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A help text of plain paragraphs, as the ⓘ explanations of Réglages show them.
struct SettingsInfoText: View {
    let paragraphs: [String]

    init(_ paragraphs: [String]) { self.paragraphs = paragraphs }

    var body: some View {
        VStack(alignment: .leading) {
            ForEach(paragraphs, id: \.self) { Text($0) }
        }
    }
}
