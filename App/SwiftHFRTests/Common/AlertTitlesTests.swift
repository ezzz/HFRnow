@testable import SwiftHFR
import Testing

/// #1175 (HIG › Alerts: a title says what failed or what is asked): the error and question alerts of the app. The icon alert keeps
/// legacy's « Erreur » (`AppSettingsView.swift:632`, #1901), the conversation rows' alert legacy's « Action impossible »
/// (`MPListView.swift:727`, #676) and the MP storage's legacy's « Stockage MP », « Oups ! » and « Erreur » (`MPStorage.m:91, 763, 889`,
/// `AppSettingsView.swift:629`, #1717, #2035): none is in the list.
struct AlertTitlesTests {
    private let all = [
        AlertTitles.pseudoAddFailed, AlertTitles.pseudoAlreadyListed, AlertTitles.pseudoRemoveFailed, AlertTitles.listResetFailed,
        AlertTitles.accountSwitchFailed, AlertTitles.accountRemoveFailed,
        AlertTitles.logOut,
        AlertTitles.markUnreadFailed, AlertTitles.flagRemoveFailed,
        AlertTitles.imageHostQuestion, AlertTitles.gifServiceQuestion,
        AlertTitles.superFavoriteSaveFailed, AlertTitles.quoteFailed, AlertTitles.replyFailed, AlertTitles.pollResultsQuestion,
        AlertTitles.deleteConversationQuestion
    ]

    @Test func noTitleIsTheGenericOneTheIssueNames() {
        let generic = [
            "Erreur", "Icône", "Action impossible", "Stockage MP", "Hébergeur d'images", "Service de GIF", "Alerte Qualitay",
            "Sans stockage MP"
        ]
        #expect(!all.contains { generic.contains($0) })
    }

    @Test func eachTitleIsDistinct() {
        #expect(Set(all).count == all.count)
    }

    @Test func questionsEndWithAQuestionMarkAndFailuresDoNot() {
        let questions = [
            AlertTitles.imageHostQuestion, AlertTitles.gifServiceQuestion, AlertTitles.pollResultsQuestion,
            AlertTitles.deleteConversationQuestion
        ]
        #expect(questions.allSatisfy { $0.hasSuffix(" ?") })
        #expect(all.filter { !questions.contains($0) }.allSatisfy { !$0.hasSuffix("?") })
    }

    @Test func eachTitleNamesItsSituation() {
        #expect(AlertTitles.pseudoAddFailed == "Ajout impossible")
        #expect(AlertTitles.pseudoRemoveFailed == "Suppression impossible")
        #expect(AlertTitles.iconChangeFailed == "Erreur")
        #expect(AlertTitles.accountSwitchFailed == "Changement de compte impossible")
        #expect(AlertTitles.mpStorageCreation == "Stockage MP" && AlertTitles.mpStorageOff == "Oups !")
        #expect(AlertTitles.mpStorageSwitchFailed == "Erreur")
    }
}
