import SwiftUI

// New in SwiftHFR (#1690, operator 2026-12-07): legacy's bottom bar has no page bubble (`MessagesView.swift:5639-5690` @ 87fe0d1c).
// Off, the bar is legacy's; on, the « N / M » bubble of #820, #961 and #1419 is back, unchanged. GAP-060. On the iPhone Duo it is on
// by default (operator, 2026-12-09, #1831: the title that opens the page sheet is far from the thumb there): a departure from
// « experimental options are off by default », by operator decision; the switch still turns it off.
/// The « N / M » page bubble of the reader's bottom bar, behind Réglages › Expérimental › « Pastille de page » (#1690).
enum PageBubbleOption {
    /// The switch's label.
    static let title = "Pastille de page"

    /// What the switch changes, shown under the ⓘ (`ExperimentalFeature.explanation`).
    static let explanation = "Affiche en fin de page, dans la barre du bas du lecteur, la pastille « N / M » qui ouvre le choix de page "
        + "(iPhone, iPad et colonne latérale de l’iPhone Duo). Activée par défaut sur l’iPhone Duo, désactivée ailleurs. Désactivé : "
        + "la barre de l’app historique, sans pastille ; le choix de page reste dans « … » et sur le titre."

    /// Whether the bar offers the bubble: the user's choice, else on for the iPhone Duo and off elsewhere (#1831).
    @MainActor
    static func isOn(_ experimental: ExperimentalSettings?, on kind: PhoneDisplayKind) -> Bool {
        ExperimentalSettings.isOn(.pageBubble, in: experimental, on: kind)
    }

    /// Whether the bubble is drawn: only with the option, at the end of the page, and for VoiceOver everywhere (hiding it is
    /// visual only, #820). Without the option nothing is drawn, VoiceOver included: « … » carries the page choice.
    static func shows(isOn: Bool, atPageEnd: Bool, voiceOver: Bool) -> Bool {
        isOn && (atPageEnd || voiceOver)
    }
}

extension ReaderPageButtons {
    /// The "N / M" bubble and its page menu; nothing to choose on a single page.
    /// EXPERIMENTAL(pageBubble, #1690): restores the bubble of #820 / #961 / #1419, which the default bar no longer draws.
    func bubble(_ page: ReaderPage) -> some View {
        Menu {
            ReaderPageMenuItems(model: model, maxPage: page.maxPage, askPage: askPage).menuItemsInLabelColor()
        } label: {
            // A page loading shows here, as the shipped page bar did.
            if model.isLoading { ProgressView() } else { Text("\(page.currentPage) / \(page.maxPage)").monospacedDigit() }
        }
        // Under an open composer the page ignores its taps (#653): the menu stays shut.
        .disabled(page.maxPage <= 1 || model.suspendsPageInteractions)
        .accessibilityLabel("Page \(page.currentPage) sur \(page.maxPage)")
        .accessibilityHint("Choisir une page")
    }
}
