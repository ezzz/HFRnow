import Foundation
@testable import SwiftHFR
import SwiftUI
import Testing

/// #2055 (operator, 2026-12-24): « Tous les mots clés » is off by default, as legacy; the key is legacy's, and a value already set is kept.
/// The tests read through `AppStorage` itself, the mechanism the picker's switch uses, with the picker's key and default.
struct SmileySearchOptionsTests {
    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let suite = "SmileySearchOptionsTests.\(name)"
        let store = try #require(UserDefaults(suiteName: suite))
        store.removePersistentDomain(forName: suite)
        return store
    }

    private func storage(_ store: UserDefaults) -> AppStorage<Bool> {
        AppStorage(wrappedValue: SmileySearchOptions.allKeywordsDefault, SmileySearchOptions.allKeywordsKey, store: store)
    }

    @Test func theKeyIsLegacys() {
        #expect(SmileySearchOptions.allKeywordsKey == "AnswerView.smileys.search.allKeywords")
    }

    @Test func anUnsetKeyReadsAsOff() throws {
        let store = try defaults()
        #expect(store.object(forKey: SmileySearchOptions.allKeywordsKey) == nil)
        #expect(!storage(store).wrappedValue)
    }

    @Test func aValueTheUserSetIsKept() throws {
        let store = try defaults()
        store.set(false, forKey: SmileySearchOptions.allKeywordsKey)
        #expect(!storage(store).wrappedValue)
        store.set(true, forKey: SmileySearchOptions.allKeywordsKey)
        #expect(storage(store).wrappedValue)
    }
}
