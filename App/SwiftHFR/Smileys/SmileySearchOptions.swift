import Foundation

/// The smiley search's stored options.
enum SmileySearchOptions {
    /// Legacy's key (`AnswerView.smileys.search.allKeywords`, `AnswerView.swift:2033` @ 87fe0d1c): a value a user already set,
    /// in legacy or in SwiftHFR, is kept.
    static let allKeywordsKey = "AnswerView.smileys.search.allKeywords"
    /// « Tous les mots clés » is on until the user turns it off (operator, 2026-12-07, #1684: legacy's default is off). Only an
    /// unset key reads as this: it is the `@AppStorage` default of the picker's switch.
    static let allKeywordsDefault = true
}
