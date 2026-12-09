import HFRStorage
import SwiftUI

// New in SwiftHFR (#1754, operator 2026-12-08): legacy has no erase of its upload history (`rehostImagesSwiftUI.json` @ 87fe0d1c).
/// « Effacer l'historique des uploads et ses liens » (ADR 0013 Amendment 8): every delete link of the app, orphans included, in
/// one Keychain call that reads no value, then the device's upload history, then the history's iCloud key when the sync is
/// wired. It deletes no image on the host, and works whatever the option's state. The erase of an HFR account (LOT-157)
/// does not reach this history, which follows the Apple ID.
struct UploadHistoryEraser: Sendable {
    let links: any UploadDeleteLinks
    let history: any ImageUploadHistoryStoring
    /// The iCloud sync of the lists, when the app runs it (not wired in the app yet): its key is removed too.
    let synced: SyncedListsStore?

    /// The app's stores: the links' Keychain service and the one history store.
    static let live = UploadHistoryEraser(links: KeychainUploadDeleteLinks(), history: ImageUploadServices.liveHistory, synced: nil)

    /// What the erase reached.
    enum Outcome: Equatable, Sendable {
        /// Links and history erased.
        case erased
        /// Some part failed (French names), the rest is erased.
        case partial([String])
    }

    /// Erases the links first (they are the secret), then the history and its iCloud key.
    func erase() async -> Outcome {
        var failures: [String] = []
        let links = links
        if await Task.detached(operation: { (try? links.removeAll()) == nil }).value { failures.append("les liens de suppression") }
        if let synced { await synced.eraseRehostHistory() }
        do {
            try await history.eraseAll()
        } catch {
            failures.append("l’historique des images envoyées")
        }
        return failures.isEmpty ? .erased : .partial(failures)
    }
}

/// The button, its confirmation and its result, in the option's settings and on the data-erase screen.
struct UploadHistoryEraseButton: View {
    var eraser: UploadHistoryEraser = .live
    @State private var isAsking = false
    @State private var isErasing = false
    @State private var outcome: UploadHistoryEraser.Outcome?

    /// The action's label; `nonisolated`, as a `View`'s statics are main-actor (tests read it).
    nonisolated static let title = "Effacer l’historique des uploads et ses liens"
    /// The confirmation's text.
    nonisolated static let message = "L’historique des images envoyées et leurs liens de suppression sont effacés de cet "
        + "appareil et du trousseau iCloud. Les images restent en ligne chez l’hébergeur et ne pourront plus être supprimées "
        + "depuis l’application."

    var body: some View {
        Button(Self.title, systemImage: "trash", role: .destructive) { isAsking = true }
            .themedDestructive()
            .disabled(isErasing)
            .confirmationDialog("Effacer l’historique des uploads ?", isPresented: $isAsking, titleVisibility: .visible) {
                Button("Effacer", role: .destructive) {
                    Task {
                        isErasing = true
                        outcome = await eraser.erase()
                        isErasing = false
                    }
                }
            } message: {
                Text(Self.message)
            }
        if let outcome {
            Text(Self.text(outcome)).font(.footnote).foregroundStyle(.secondary)
        }
    }

    /// The result line.
    static func text(_ outcome: UploadHistoryEraser.Outcome) -> String {
        switch outcome {
        case .erased: "Historique des uploads et liens de suppression effacés."
        case .partial(let failures): "N’ont pas pu être effacés : \(failures.joined(separator: ", "))."
        }
    }
}
