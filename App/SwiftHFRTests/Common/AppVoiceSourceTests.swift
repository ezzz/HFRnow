import Foundation
import Testing

/// #1929: the app addresses the member with « vous », as legacy @ 87fe0d1c (« Connectez-vous pour accéder aux favoris »,
/// `HFRswift/Swift/Favorites.swift:669`). Every text of the app and of HFRKit is read in the sources, so a new screen that says
/// « tu » fails here. HFR's own texts and the members' are not the app's: they come from the forum, or are listed below.
struct AppVoiceSourceTests {
    private static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Swift files whose texts are not the app's.
    private static let exempt: [String: String] = [
        "App/SwiftHFR/CaptureMode/CapturePages.swift": "HFR's pages, as captured"
    ]

    private static func swiftSources() throws -> [(file: String, text: String)] {
        let root = repository.standardizedFileURL.path
        var result: [(file: String, text: String)] = []
        for folder in ["App/SwiftHFR", "Packages/HFRKit/Sources"] {
            let enumerator = try #require(
                FileManager.default.enumerator(at: repository.appending(path: folder), includingPropertiesForKeys: nil)
            )
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                let file = String(url.standardizedFileURL.path.dropFirst(root.count + 1))
                if exempt[file] == nil { result.append((file, try String(contentsOf: url, encoding: .utf8))) }
            }
        }
        return result
    }

    @Test(arguments: [
        ("Connecte-toi pour voter.", ["Connecte-toi"]),
        ("Réessaie dans un instant.", ["Réessaie"]),
        ("Vérifie ta connexion puis réessaie.", ["Vérifie", "ta", "réessaie"]),
        ("Ajoute un pseudo pour charger tes favoris.", ["Ajoute", "tes"]),
        ("Choisis-la à nouveau.", ["Choisis-la"]),
        ("Retire-les puis envoie.", ["Retire-les", "envoie"]),
        ("Rien n’a été envoyé : retire le sondage, ", ["retire"]),
        ("Le forum te considère comme déconnecté.", ["te"]),
        ("On t’a cité", ["t’"]),
        ("Veux-tu qu'il soit créé ?", ["tu"]),
        ("Vote à nouveau.", ["Vote"]),
        ("Actualise ; ne vote pas à nouveau.", ["Actualise", "vote"]),
        ("Écris un message.", ["Écris"]),
        ("Lecture impossible. Ouvre le lien de la vidéo.", ["Ouvre"])
    ])
    func findsTheFamiliarForm(text: String, words: [String]) {
        #expect(FamiliarAddress.words(in: text) == words)
    }

    @Test(arguments: [
        "Connectez-vous pour accéder aux favoris", "Votre session a expiré : rien n’a été envoyé.", "Retirez-les puis envoyez.",
        "Je vous écris pour vous demander de supprimer mon compte", "Alerte Modération", "Alerte Qualitay créée.", "Vote annulé",
        "Ce sondage n’accepte plus de vote.", "Recherche en cours…", "À propos du filtre des posts", "Copie de l’image",
        "Ouvre le sondage pour voter", "Icône « + » : ouvre votre brouillon du sujet", "Envoi non confirmé",
        "Voir le message qui cite celui-ci",
        "Désactivé : les liens s’ouvrent dans l’app.", "a-t-il", "peut-être", "Un autre message est en cours d’écriture."
    ])
    func leavesTheOtherTextsAlone(text: String) {
        #expect(FamiliarAddress.words(in: text).isEmpty)
    }

    @Test func readsTheLiteralsOfASource() {
        let source = #"""
            // "Réessaie" in a comment
            let a = "Un \(count == 1 ? "sujet" : names["x (y)"]) lu" // "tu"
            let b = "Dites \"oui\""
            let c = /[^"]/
            let d = "Fin"
            """#
        #expect(SwiftStringLiterals.literals(in: source).map(\.text).filter { $0 != "]/" }
            == ["sujet", "x (y)", "Un … lu", "Dites \"oui\"", "Fin"])
        #expect(SwiftStringLiterals.literals(in: source).last?.line == 5)
    }

    @Test func everyTextOfTheAppSaysVous() throws {
        let offenders = try Self.swiftSources().flatMap { source in
            SwiftStringLiterals.literals(in: source.text).compactMap { literal in
                let words = FamiliarAddress.words(in: literal.text)
                return words.isEmpty ? nil : "\(source.file):\(literal.line) \(words) in « \(literal.text) »"
            }
        }
        #expect(offenders.isEmpty, "say « vous »: \(offenders.joined(separator: "\n"))")
    }

    /// The verb phrase that ends « …, puis \(action). » is a word alone (« votez »), which the sweep above cannot tell from a noun.
    @Test func whatToDoAfterAnExpiredSessionSaysVous() throws {
        let actions = try Self.swiftSources().flatMap { source in
            source.text.matches(of: /sessionExpired\(then: "([^ "]+)/).map { String($0.output.1) }
        }
        #expect(!actions.isEmpty)
        #expect(actions.allSatisfy { $0.hasSuffix("ez") }, "\(actions)")
    }

    /// The other files whose texts reach the member: the reader's script, « Crédits » and the usage texts of the project. The
    /// charter is HFR's own.
    @Test(arguments: [
        "App/SwiftHFR/Reader/Resources/reader.js", "App/SwiftHFR/Resources/static-credits.html",
        "App/Config/Info-Keys.plist", "App/SwiftHFR.xcodeproj/project.pbxproj"
    ])
    func everyOtherFileSaysVous(file: String) throws {
        let offenders = try Self.lines(of: file).compactMap { number, line in
            let words = FamiliarAddress.words(in: line)
            return words.isEmpty ? nil : "\(file):\(number) \(words)"
        }
        #expect(offenders.isEmpty, "say « vous »: \(offenders.joined(separator: "\n"))")
    }

    /// « Nouveautés » tells what the app does in the third person (« la fusion garde… »), so its imperatives are looked for in
    /// the app's texts it quotes only.
    @Test func theNewsSaysVousAndQuotesTheAppAsItSpeaks() throws {
        let file = "App/SwiftHFR/Resources/changelog-v1.json"
        let offenders = try Self.lines(of: file).compactMap { number, line in
            let quotes = line.matches(of: /«([^»]*)»/).map { String($0.output.1) }
            let words = FamiliarAddress.words(in: line, imperatives: false) + quotes.flatMap { FamiliarAddress.words(in: $0) }
            return words.isEmpty ? nil : "\(file):\(number) \(words)"
        }
        #expect(offenders.isEmpty, "say « vous »: \(offenders.joined(separator: "\n"))")
    }

    private static func lines(of file: String) throws -> [(number: Int, line: String)] {
        try String(contentsOf: repository.appending(path: file), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { ($0.offset + 1, String($0.element)) }
    }
}
