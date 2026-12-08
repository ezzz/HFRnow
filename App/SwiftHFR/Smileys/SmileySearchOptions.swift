import Foundation

/// The smiley search's stored options.
enum SmileySearchOptions {
    /// Legacy's key (`AnswerView.smileys.search.allKeywords`, `AnswerView.swift:2033` @ 87fe0d1c): a value a user already set,
    /// in legacy or in SwiftHFR, is kept.
    static let allKeywordsKey = "AnswerView.smileys.search.allKeywords"
    /// « Tous les mots clés » is on until the user turns it off (operator, 2026-12-07, #1684: legacy's default is off). Only an
    /// unset key reads as this; `@AppStorage` falls back to it the same way `allKeywords(in:)` does.
    static let allKeywordsDefault = true

    /// The stored value of « Tous les mots clés » in `defaults`, `allKeywordsDefault` when nothing was set.
    static func allKeywords(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: allKeywordsKey) as? Bool ?? allKeywordsDefault
    }
}
