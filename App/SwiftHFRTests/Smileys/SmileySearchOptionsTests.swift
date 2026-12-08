import Foundation
@testable import SwiftHFR
import Testing

/// #1684 (operator, 2026-12-07): « Tous les mots clés » is on by default; the key is legacy's, and a value already set is kept.
struct SmileySearchOptionsTests {
    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let suite = "SmileySearchOptionsTests.\(name)"
        let store = try #require(UserDefaults(suiteName: suite))
        store.removePersistentDomain(forName: suite)
        return store
    }

    @Test func theKeyIsLegacys() {
        #expect(SmileySearchOptions.allKeywordsKey == "AnswerView.smileys.search.allKeywords")
    }

    @Test func anUnsetKeyReadsAsOn() throws {
        let store = try defaults()
        #expect(store.object(forKey: SmileySearchOptions.allKeywordsKey) == nil)
        #expect(SmileySearchOptions.allKeywords(in: store))
        #expect(SmileySearchOptions.allKeywordsDefault)
    }

    @Test func aValueTheUserSetIsKept() throws {
        let store = try defaults()
        store.set(false, forKey: SmileySearchOptions.allKeywordsKey)
        #expect(!SmileySearchOptions.allKeywords(in: store))
        store.set(true, forKey: SmileySearchOptions.allKeywordsKey)
        #expect(SmileySearchOptions.allKeywords(in: store))
    }
}
