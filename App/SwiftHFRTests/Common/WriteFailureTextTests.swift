import Foundation
import HFRNetwork
import Testing

@testable import SwiftHFR

/// #1538: the sentences of a failed write live in `WriteFailureText`; the catalogs call them and keep no copy.
struct WriteFailureTextTests {
    private static let url = URL(string: "https://forum.hardware.fr/")!
    private static let cases: [(NetworkError, String)] = [
        (.offline, "Pas de connexion à internet : rien n’a été envoyé. Réessaie une fois connecté."),
        (.timedOut, "Le forum ne répond pas : rien n’a été envoyé. Réessaie dans quelques instants."),
        (.cancelled, "Vote annulé : rien n’a été envoyé."),
        (.httpStatus(code: 503, url: Self.url), "Le forum a renvoyé l’erreur 503 : rien n’a été envoyé. Réessaie plus tard."),
        (.invalidRequest, "La connexion au forum a échoué : rien n’a été envoyé. Réessaie."),
        (.invalidResponse, "La connexion au forum a échoué : rien n’a été envoyé. Réessaie."),
        (.unscripted, "La connexion au forum a échoué : rien n’a été envoyé. Réessaie.")
    ]

    @Test func everyNetworkCaseHasItsSentence() {
        for (error, sentence) in Self.cases {
            #expect(WriteFailureText.network(error, cancelled: "Vote annulé") == sentence, "\(error)")
        }
    }

    @Test func theCancelledNounIsTheCallers() {
        #expect(WriteFailureText.network(.cancelled, cancelled: "Envoi annulé") == "Envoi annulé : rien n’a été envoyé.")
        #expect(WriteFailureText.network(.cancelled, cancelled: "Alerte annulée") == "Alerte annulée : rien n’a été envoyé.")
    }

    /// The login sentences say what failed without « rien n’a été envoyé ».
    @Test func withoutConsequenceTheSentencesStayShort() {
        let none: String? = nil
        #expect(WriteFailureText.network(.offline, cancelled: "", consequence: none) == "Pas de connexion à internet. Vérifie le réseau puis réessaie.")
        #expect(WriteFailureText.network(.timedOut, cancelled: "", consequence: none) == "Le forum ne répond pas. Réessaie dans quelques instants.")
        #expect(WriteFailureText.network(.httpStatus(code: 500, url: Self.url), cancelled: "", consequence: none) == "Le forum a renvoyé l’erreur 500. Réessaie plus tard.")
        #expect(WriteFailureText.network(.transport, cancelled: "", consequence: none) == "La connexion au forum a échoué. Réessaie.")
    }

    @Test func theExpiredSessionSentenceNamesTheNextStep() {
        #expect(WriteFailureText.sessionExpired(then: "vote")
            == "Ta session a expiré : rien n’a été envoyé. Reconnecte-toi depuis le menu Comptes, puis vote.")
    }
}

/// A new copy of the sentences must fail here (#836 rule: one family, one claim).
struct WriteFailureTextSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static let shared = "Common/WriteFailureText.swift"

    private static func sources() throws -> [(file: String, text: String)] {
        let root = appSources.standardizedFileURL.path
        let enumerator = try #require(FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil))
        var result: [(file: String, text: String)] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let file = String(url.standardizedFileURL.path.dropFirst(root.count + 1))
            result.append((file, try String(contentsOf: url, encoding: .utf8)))
        }
        return result
    }

    private static let copies = [
        "Pas de connexion à internet : rien n’a été envoyé",
        "Le forum ne répond pas : rien n’a été envoyé",
        "Le forum a renvoyé l’erreur \\(code) : rien n’a été envoyé",
        "La connexion au forum a échoué : rien n’a été envoyé",
        "Ta session a expiré : rien n’a été envoyé",
        "Réessaie une fois connecté"
    ]

    @Test func onlyTheSharedTableWritesTheNetworkAndSessionSentences() throws {
        let sources = try Self.sources()
        for fragment in Self.copies {
            let files = sources.filter { $0.text.contains(fragment) }.map(\.file)
            #expect(files.isEmpty || files == [Self.shared], "« \(fragment) » is written in \(files): call WriteFailureText")
        }
    }

    @Test func noWriteSentenceUsesAStraightApostropheAfterNothingWasSent() throws {
        let files = try Self.sources().filter { $0.text.contains("rien n'a été envoyé") }.map(\.file)
        #expect(files.isEmpty, "straight apostrophe in \(files)")
    }
}
