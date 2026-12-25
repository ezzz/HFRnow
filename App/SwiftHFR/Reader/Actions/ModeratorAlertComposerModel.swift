import Foundation
import HFRClient
import Observation

// Port of HFRswift/Swift/MessagesView.swift (ModerationAlertComposerView: `canSend`, `submitAlert`, `:7415-7524`) @ 87fe0d1c.
// Differences: GAP-070; only HFR's confirmation is a success.
/// The reason sheet of one alert (LOT-135): one send at a time. HFR's confirmation closes it; any failure is legacy's alert over the
/// sheet, which keeps the reason (#2033). The app never sends it again by itself.
@MainActor
@Observable
final class ModeratorAlertComposerModel: Identifiable {
    /// Legacy's warning, above the reason (`MessagesView.swift:7427-7428` @ 87fe0d1c).
    static let warning =
        "Attention : le message que vous écrivez ici sera envoyé directement aux modérateurs via message privé ou e-mail."

    /// The reason typed by the user.
    var reason = ""
    /// Why the last send failed while the sheet stays open; the view clears it.
    var error: String?
    /// A send is running: "Annuler" and "Envoyer" wait for it.
    private(set) var isSending = false
    /// HFR confirmed: nothing more is sent from the closing sheet, even by a late tap.
    private(set) var isFinished = false

    private let alert: PreparedModeratorAlert
    private let finish: @MainActor (ModeratorAlertComposerModel, String) -> Void

    /// The sheet of `alert`; `finish` gets this sheet's model and HFR's sentence, closes that sheet if it is still the one on screen
    /// and tells the reader.
    init(alert: PreparedModeratorAlert, finish: @escaping @MainActor (ModeratorAlertComposerModel, String) -> Void) {
        self.alert = alert
        self.finish = finish
    }

    /// "Envoyer" is enabled for a non-blank reason when nothing is being sent (legacy `canSend`).
    var canSend: Bool {
        !isSending && !isFinished && !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Sends the reason once (legacy `submitAlert`). Only HFR's confirmation closes the sheet.
    func send() async {
        guard canSend else { return }
        isSending = true
        defer { isSending = false }
        do throws(ModeratorAlertError) {
            let sentence = try await alert.send(reason).trimmingCharacters(in: .whitespacesAndNewlines)
            isFinished = true
            finish(self, sentence.isEmpty ? "Alerte envoyée." : sentence)
        } catch {
            self.error = ModeratorAlertMessages.failure(error)
        }
    }
}
