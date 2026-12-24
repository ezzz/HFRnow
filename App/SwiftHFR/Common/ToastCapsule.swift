import SwiftUI

/// What a short notice shows: the text, and a count that grows with every show so a repeated text is shown and announced
/// again and an old timer never hides a newer notice (#1541).
struct MenuFeedbackState: Equatable {
    /// How long a menu confirmation stays (legacy toast; shorter than a sentence of HFR, `ConfirmationAutoDismiss.delay`).
    static let delay: Duration = .seconds(2)

    /// How long a notice of the smiley picker and the image viewer stays (unchanged by #1541; the menu's is `delay`).
    static let noticeDelay: Duration = .seconds(2.5)

    private(set) var text: String?
    private(set) var serial = 0

    /// Shows `text`, replacing the one on screen.
    mutating func show(_ text: String) {
        self.text = text
        serial += 1
    }

    /// Hides the notice `serial` stands for; false (nothing changed) when a newer one replaced it.
    @discardableResult
    mutating func clear(serial: Int) -> Bool {
        guard serial == self.serial, text != nil else { return false }
        text = nil
        return true
    }
}

/// The glass capsule of every transient notice (« Lien copié », a smiley added, « Photo enregistrée »). The model owns the
/// timer (`ConfirmationAutoDismiss`), which never runs under VoiceOver, so a tap or the « Fermer » action is the way out
/// there (#1541).
struct ToastCapsule: View {
    let text: String
    /// Hides the notice; reached by a tap and by VoiceOver's « Fermer ».
    let dismiss: () -> Void

    var body: some View {
        Text(text)
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
            .glassShadow(radius: 10)
            .onTapGesture(perform: dismiss)
            .accessibilityAction(named: "Fermer", dismiss)
    }
}
