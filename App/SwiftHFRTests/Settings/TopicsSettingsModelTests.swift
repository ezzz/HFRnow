import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor
struct TopicsSettingsModelTests {
    @Test func emptyStoreShowsTheLegacyDefaults() {
        let model = TopicsSettingsModel(store: InMemorySettingsStore())
        #expect(model.messageStyle == .modern)
        #expect(!model.showsSignatures)
        #expect(model.swipesPages)
    }

    @Test func storedLegacyValuesAreShown() {
        let store = InMemorySettingsStore([
            "theme_style": .int(0), "display_sig": .string("yes"), "topic_page_swipe_navigation": .bool(false)
        ])
        let model = TopicsSettingsModel(store: store)
        #expect(model.messageStyle == .classic)
        #expect(model.showsSignatures)
        #expect(!model.swipesPages)
    }

    @Test func everyChangeIsWrittenUnderItsLegacyKeyAndShape() {
        let store = InMemorySettingsStore()
        let model = TopicsSettingsModel(store: store)
        #expect(store.rawValue(forKey: "theme_style") == nil) // creating writes nothing
        model.messageStyle = .classic
        model.showsSignatures = true
        model.swipesPages = false
        #expect(store.rawValue(forKey: "theme_style") == .int(0))
        #expect(store.rawValue(forKey: "display_sig") == .string("yes"))
        #expect(store.rawValue(forKey: "topic_page_swipe_navigation") == .bool(false))
    }

    /// Legacy's default, `quick` (`Common.swift:261-263` @ 87fe0d1c; #1903).
    @Test func theReplyButtonDefaultsToQuickAndIsWrittenUnderLegacysKeyAndValues() {
        let store = InMemorySettingsStore()
        let model = TopicsSettingsModel(store: store)
        #expect(model.replyButton == .quick)
        #expect(store.rawValue(forKey: "reply_button_behavior") == nil) // creating writes nothing
        model.replyButton = .forum
        #expect(store.rawValue(forKey: "reply_button_behavior") == .string("forum"))
        model.replyButton = .hidden
        #expect(store.rawValue(forKey: "reply_button_behavior") == .string("hidden"))
    }

    @Test func anImportedReplyButtonValueIsShownAndAnUnknownOneReadsAsTheDefault() {
        #expect(TopicsSettingsModel(store: InMemorySettingsStore(["reply_button_behavior": .string("hidden")])).replyButton == .hidden)
        #expect(TopicsSettingsModel(store: InMemorySettingsStore(["reply_button_behavior": .string("floating")])).replyButton == .quick)
        #expect(TopicsSettingsModel(store: InMemorySettingsStore(["reply_button_behavior": .string("forum")])).replyButton == .forum)
    }

    @Test func theTitlesAreLegacys() {
        #expect(ReplyButtonBehavior.allCases.map(\.title) == ["Réponse rapide", "Répondre comme le forum", "Pas d’icône"])
    }

    /// LOT-118: "Masquer les pseudos blacklistés" reads and writes the legacy key.
    @Test func theHideBlocklistedRowUsesItsLegacyKey() {
        let store = InMemorySettingsStore()
        let model = TopicsSettingsModel(store: store)
        #expect(!model.hidesBlocklisted)
        model.hidesBlocklisted = true
        #expect(store.rawValue(forKey: "blacklist_hide_pseudo") == .bool(true))
        #expect(TopicsSettingsModel(store: store).hidesBlocklisted)
    }

    /// A fresh install stores « Réponse rapide » (legacy's, #1903), and the choices have legacy's names.
    @Test func theReplyButtonStartsOnTheQuickReply() {
        #expect(TopicsSettingsModel(store: InMemorySettingsStore()).replyButton == .quick)
        #expect(ReplyButtonBehavior.allCases.map(\.title) == ["Réponse rapide", "Répondre comme le forum", "Pas d’icône"])
    }
}
