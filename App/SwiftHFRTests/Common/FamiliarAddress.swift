import Foundation

/// Finds the French « tu » form in a text shown to the member (#1929): the pronouns and possessives, and the imperatives of the
/// second person singular (« Réessaie », « Ajoute un pseudo », « choisis-la »).
///
/// Many of those imperatives are also a noun (« Alerte Modération », « le vote ») or the third person (« Ouvre le sondage »,
/// what a VoiceOver hint says of a control), so a verb is matched as far as its spelling allows: anywhere, only where a clause
/// starts, or only with a complement after it.
enum FamiliarAddress {
    /// The words that show the « tu » form, in the order of the text.
    /// - Parameter imperatives: false for a text that tells what the app does, where a verb alone is a third person.
    static func words(in text: String, imperatives: Bool = true) -> [String] {
        let whole = NSRange(text.startIndex..., in: text)
        return (imperatives ? pronouns + verbs : pronouns).flatMap { pattern in
            pattern.matches(in: text, range: whole).compactMap { match in
                Range(match.range(at: 1), in: text).map { (offset: match.range(at: 1).location, word: String(text[$0])) }
            }
        }
        .sorted { $0.offset < $1.offset }
        .map(\.word)
    }

    /// Spellings that are neither a noun nor, in the app's texts, a third person.
    private static let plainVerbs = "réessaie|essaie|choisis|saisis|vérifie|actualise|connecte|reconnecte|déverrouille|renseigne|renvoie|"
        + "raccourcis|décris|mets|remets|maintiens|reviens|attends|réponds|prends|appuie|clique|sélectionne|autorise|désactive|réactive|"
        + "définis|réinitialise|recommence|remplis|réduis|patiente|peux|dois|pourras|devras"

    /// Also a third person or an adjective: an imperative where a clause starts, with a complement.
    private static let clauseVerbs = "ajoute|retire|supprime|efface|active|utilise|indique|crée|édite|modifie|envoie|donne|laisse|"
        + "consulte|regarde|relance|recharge|cherche|lance|ferme|tape|glisse|balaie|enregistre|confirme|continue|partage|bloque|"
        + "télécharge|importe|remplace|corrige|complète|contacte|installe|touche|garde|lis|fais|va|rends|suis"

    /// Also a noun: an imperative where a clause starts, before an article, « depuis », « à nouveau » or « pas ».
    private static let nounVerbs = "alerte|vote|cite|copie|recherche|filtre|note|change|charge|marque"

    /// Also what a VoiceOver hint or the text of a setting says of a control: an imperative after a full stop only.
    private static let hintVerbs = "ouvre|affiche|masque"

    private static let clauseStart = #"(?:^\s*|[.:;!?…,(]\s+|\b(?:et|ou|puis)\s+)(?:ne\s+)?"#
    private static let article = #"(?:les?|la|une?|l['’]\w+|ce|cet|cette|ces|vos|votre)\b"#

    private static let pronouns = expressions([
        // Not « TU », the forum's « topic unique »; « -toi » is found with its verb.
        #"\b((?-i:[Tt](?:u|e|on|a|es|iens|iennes?)|(?<!-)[Tt]oi))\b"#,
        #"(?<![\w'’])(t['’])(?=\w)"#
    ])

    private static let verbs = expressions([
        #"\b(\p{L}+[aes]-(?:toi|les?|la|en|y))\b"#,
        #"\b("# + plainVerbs + #")\b(?!-)"#,
        // « Je vous écris », in the account deletion mail, is a first person.
        #"(?<!\bje )(?<!\bvous )\b(écris)\b"#,
        clauseStart + "(" + clauseVerbs
            + #")(?=\s+(?:"# + article + #"|(?:de|du|des|à|au|aux|dans|sur|depuis|avec|tous|toutes?|pas)\b|«))"#,
        clauseStart + "(" + nounVerbs + #")(?=\s+(?:"# + article + #"|(?:depuis|à nouveau|pas)\b))"#,
        #"\bpuis\s+("# + clauseVerbs + "|" + nounVerbs + "|" + hintVerbs + #")\b"#,
        #"[.!?]\s+("# + hintVerbs + #")(?=\s+"# + article + ")"
    ])

    private static func expressions(_ patterns: [String]) -> [NSRegularExpression] {
        patterns.map { pattern in
            do {
                return try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            } catch {
                preconditionFailure("invalid pattern \(pattern): \(error)")
            }
        }
    }
}
