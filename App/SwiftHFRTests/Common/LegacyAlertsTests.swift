import Foundation
@testable import SwiftHFR
import Testing

/// #2033: the confirmations and error alerts are legacy's @ 87fe0d1c, title and buttons, and nothing legacy does not ask is asked. The
/// views' alerts have no unit seam: the sources are read.
struct LegacyAlertsTests {
    private static let app = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR")

    private func source(_ file: String) throws -> String {
        try String(contentsOf: Self.app.appending(path: file), encoding: .utf8)
    }

    @Test func theButtonsAreLegacys() {
        #expect(AlertVerbs.non == "Non")
        #expect(AlertVerbs.oui == "Oui")
        #expect(AlertVerbs.cancel == "Annuler")
    }

    @Test func theTitlesAreLegacys() {
        #expect(AlertTitles.error == "Erreur")
        #expect(AlertTitles.actionFailed == "Action impossible")
        #expect(AlertTitles.logOut == "Déconnexion")
        #expect(AlertTitles.quoteFailed == "Citation impossible")
        #expect(AlertTitles.replyFailed == "Réponse impossible")
        #expect(AlertTitles.pollResultsQuestion == "Voir les résultats ?")
        #expect(AlertTitles.deleteConversationQuestion == "Supprimer ce MP ?")
        // MP storage (`MPStorage.m:91, 763, 889`, `AppSettingsView.swift:629`, #2035).
        #expect(AlertTitles.mpStorageCreation == "Stockage MP" && AlertTitles.mpStorageOff == "Oups !")
        #expect(AlertTitles.mpStorageSwitchFailed == "Erreur")
    }

    /// `MessagesView.swift:5521-5541`: « Non » first, « Oui » destructive for a delete.
    @Test func deletingAMessageAndTheModeratorsMailAskNonOui() throws {
        let delete = try source("Reader/Actions/ReaderEditFlow.swift")
        #expect(delete.contains("Button(AlertVerbs.non, role: .cancel) {}"))
        #expect(delete.contains("Button(AlertVerbs.oui, role: .destructive)"))
        let mail = try source("Reader/Actions/ReaderAlertFlow.swift")
        #expect(mail.contains("Button(AlertVerbs.non, role: .cancel) {}"))
        #expect(mail.contains("Button(AlertVerbs.oui) {"))
    }

    /// The pseudo lists and the app icon (`AppSettingsView.swift:632, 735`), the rows of every list (`Favorites.swift:906`,
    /// `MainWindow.swift:939`, `MPListView.swift:726`).
    @Test(arguments: [
        ("Settings/PseudoListEditorView.swift", ".alert(AlertTitles.error"), ("Settings/AppIconPickerRow.swift", "AlertTitles.error"),
        ("Navigation/TopicListView+FlagButtons.swift", "AlertTitles.actionFailed"),
        ("Messages/MessageRowMenu.swift", "AlertTitles.actionFailed"), ("Messages/MessageListView.swift", "AlertTitles.actionFailed")
    ])
    func theErrorAlertsHaveLegacysTitle(file: String, title: String) throws {
        #expect(try source(file).contains(title), "\(file)")
    }

    /// Closing a sheet, removing an uploaded image, emptying the archived drafts, a first GIF or upload: legacy asks nothing.
    @Test(arguments: [
        "Composer/PollCreationSheet.swift", "Common/TitlePromptSheet.swift", "Reader/Actions/ModeratorAlertComposerView.swift",
        "Composer/ArchivedDraftsView.swift", "Composer/ImageUpload/ImageUploadView.swift", "Composer/Gif/GifPickerView.swift"
    ])
    func nothingIsAsked(file: String) throws {
        let source = try source(file)
        #expect(!source.contains("confirmationDialog"), "\(file)")
        #expect(!source.contains("interactiveDismissDisabled"), "\(file)")
    }

    /// The AQ sheet's words (`MessagesView.swift:5445-5450`).
    @Test func theAQSheetHasLegacysWords() throws {
        let sheet = try source("Reader/Actions/ReaderQualityAlertFlow.swift")
        #expect(sheet.contains(#"navigationTitle: "Alerte Qualitay""#))
        #expect(sheet.contains(#"question: "Créer une Alerte Qualitay sur le post de \(draft.author)""#))
        #expect(sheet.contains(#"placeholder: "Ajoutez un titre""#))
    }
}
