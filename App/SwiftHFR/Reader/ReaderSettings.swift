import Foundation
import HFRModels
import HFRStorage

/// The settings the reader reads, each time it needs them (third-party images always load, as legacy forces `display_images = yes`
/// at launch, `Classes/HFRplusAppDelegate.m:118-119` @ 87fe0d1c; the layout, signatures and swipe by `TopicsSettingsModel`,
/// LOT-106; a value stored there, or migrated from legacy, is honoured).
struct ReaderSettings: Sendable {
    /// Whether third-party images load without a tap right now.
    let autoLoadsThirdPartyImages: @Sendable () -> Bool
    /// Display choices for the next document.
    let renderOptions: @Sendable () -> ReaderRenderOptions
    /// Whether a horizontal swipe changes the page (`topic_page_swipe_navigation`, default on).
    let swipesPages: @Sendable () -> Bool
    /// "Navigateur par défaut" (LOT-119): web links open in the system browser rather than in Safari's view in the app.
    var opensLinksInDefaultBrowser: @Sendable () -> Bool = { false }
    /// What the reply ("+") button does (`reply_button_behavior`, legacy's default `quick`, LOT-086, #1903).
    var replyButton: @Sendable () -> ReplyButtonBehavior = { .quick }

    /// Settings read from `store`. `pseudo` is the current account's (nil logged out),
    /// `pseudoLists` the lists the visibility policy reads each time a document is built (LOT-117; LOT-118 owns the lists).
    static func live(
        store: any SettingsStore, pseudo: String? = nil,
        pseudoLists: @escaping @Sendable () -> PseudoLists = { PseudoLists() }
    ) -> ReaderSettings {
        ReaderSettings(
            // Always, cellular included: a stored `display_images` is ignored, as legacy overwrites it at launch (#1898).
            autoLoadsThirdPartyImages: { true },
            renderOptions: {
                ReaderRenderOptions(
                    showsSignatures: store.value(for: SettingKey.displaySignatures),
                    // Legacy shows a video link as a link (GAP-058) and has no « Vidéos » setting (#1903): a stored
                    // `embedded_videos` is ignored.
                    embedsVideos: false,
                    style: store.value(for: SettingKey.themeStyle),
                    visibility: visibility(store: store, pseudo: pseudo, lists: pseudoLists())
                )
            },
            swipesPages: { store.value(for: SettingKey.topicPageSwipe) },
            opensLinksInDefaultBrowser: { store.value(for: SettingKey.opensLinksInDefaultBrowser) },
            replyButton: { store.value(for: SettingKey.replyButtonBehavior) }
        )
    }

    /// The visibility policy of the account `pseudo`: its lists and the "Masquer les pseudos blacklistés" setting.
    static func visibility(store: any SettingsStore, pseudo: String?, lists: PseudoLists) -> VisibilityPolicy {
        VisibilityPolicy(
            ownPseudo: pseudo, blocklist: lists.blocklist, allowlist: lists.allowlist,
            hidesBlockedPseudo: store.value(for: SettingKey.hideBlocklistedPosts)
        )
    }
}
