import Foundation
import HFRNetwork
import Testing

@testable import SwiftHFR

/// #1538: the sentences of a failed write live in `WriteFailureText`; the catalogs call them and keep no copy.
struct WriteFailureTextTests {
    private static let url = URL(string: "https://forum.hardware.fr/")!
    private static let cases: [(NetworkError, String)] = [
        (.offline, "Pas de connexion à internet : rien n’a été envoyé. Réessayez une fois connecté."),
        (.timedOut, "Le forum ne répond pas : rien n’a été envoyé. Réessayez dans quelques instants."),
        (.cancelled, "Vote annulé : rien n’a été envoyé."),
        (.httpStatus(code: 503, url: Self.url), "Le forum a renvoyé l’erreur 503 : rien n’a été envoyé. Réessayez plus tard."),
        (.invalidRequest(reason: "x"), "La connexion au forum a échoué : rien n’a été envoyé. Réessayez."),
        (.invalidResponse, "La connexion au forum a échoué : rien n’a été envoyé. Réessayez."),
        (.unscripted, "La connexion au forum a échoué : rien n’a été envoyé. Réessayez.")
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
        func short(_ error: NetworkError) -> String { WriteFailureText.network(error, cancelled: "", consequence: nil) }
        #expect(short(.offline) == "Pas de connexion à internet. Vérifiez le réseau puis réessayez.")
        #expect(short(.timedOut) == "Le forum ne répond pas. Réessayez dans quelques instants.")
        #expect(short(.httpStatus(code: 500, url: Self.url)) == "Le forum a renvoyé l’erreur 500. Réessayez plus tard.")
        #expect(short(.transport(code: -1)) == "La connexion au forum a échoué. Réessayez.")
    }

    @Test func theExpiredSessionSentenceNamesTheNextStep() {
        #expect(WriteFailureText.sessionExpired(then: "votez")
            == "Votre session a expiré : rien n’a été envoyé. Ajoutez de nouveau votre compte depuis le menu des comptes, puis votez.")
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
        "Votre session a expiré : rien n’a été envoyé"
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
