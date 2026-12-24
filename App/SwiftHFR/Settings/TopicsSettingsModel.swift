import HFRModels
import HFRStorage
import Observation

// Port of HFRswift/Swift/AppSettingsView.swift ("Sujets" section, `:468-511`: `theme_style`, `blacklist_hide_pseudo`,
// `topic_page_swipe_navigation`, `reply_button_behavior`, `display_sig`) @ 87fe0d1c. Differences: none; the smiley size stays dropped
// (commented out in legacy, `:499-504`).

/// The reader display rows of "Sujets": each property reads its legacy key at creation and writes it back on every change
/// (LOT-106). The open reader picks the change up from the store, see `TopicReaderModel.applyDisplaySettings()`.
@MainActor
@Observable
final class TopicsSettingsModel {
    /// Message layout (`theme_style`).
    var messageStyle: ThemeStyle {
        didSet { if messageStyle != oldValue { store.set(messageStyle, for: SettingKey.themeStyle) } }
    }
    /// Show each message's signature (`display_sig`).
    var showsSignatures: Bool {
        didSet { if showsSignatures != oldValue { store.set(showsSignatures, for: SettingKey.displaySignatures) } }
    }
    /// A horizontal swipe changes the reader's page (`topic_page_swipe_navigation`).
    var swipesPages: Bool {
        didSet { if swipesPages != oldValue { store.set(swipesPages, for: SettingKey.topicPageSwipe) } }
    }

    /// Collapse blocklisted posts to nothing instead of a tappable stub (`blacklist_hide_pseudo`, LOT-118).
    var hidesBlocklisted: Bool {
        didSet { if hidesBlocklisted != oldValue { store.set(hidesBlocklisted, for: SettingKey.hideBlocklistedPosts) } }
    }

    /// What the reader's "+" button does (`reply_button_behavior`, LOT-086).
    var replyButton: ReplyButtonBehavior {
        didSet { if replyButton != oldValue { store.set(replyButton, for: SettingKey.replyButtonBehavior) } }
    }

    @ObservationIgnored private let store: any SettingsStore

    /// Reads the current values from `store`; creating it writes nothing.
    init(store: any SettingsStore) {
        self.store = store
        messageStyle = store.value(for: SettingKey.themeStyle)
        showsSignatures = store.value(for: SettingKey.displaySignatures)
        swipesPages = store.value(for: SettingKey.topicPageSwipe)
        replyButton = store.value(for: SettingKey.replyButtonBehavior)
        hidesBlocklisted = store.value(for: SettingKey.hideBlocklistedPosts)
    }
}

extension ReplyButtonBehavior {
    /// Picker label, as legacy (`AppReplyButtonBehavior.title`, `Common.swift:243-263` @ 21173e7).
    var title: String {
        switch self {
        case .quick: "Réponse rapide"
        case .forum: "Répondre comme le forum"
        case .hidden: "Pas d’icône"
        }
    }

    /// Whether this is the choice a fresh install gets (« Réponse rapide », legacy's): marked in the info bubble.
    var isDefault: Bool { self == SettingKey.replyButtonBehavior.defaultValue }

    /// One sentence for the info bubble of the « Bouton + » row (#1062, operator decision of 2026-11-17). It follows what the
    /// code does: `quick` and `forum` open the same draft with the same quotes (LOT-086, GAP-083), but `forum` opens nothing when
    /// the quotes cannot be read (#1722), and
    /// `hidden` leaves the quote entries of the message menu.
    var explanation: String {
        switch self {
        case .quick: "Icône « + » : ouvre votre brouillon du sujet, avec les citations sélectionnées ajoutées."
        case .forum:
            "Icône crayon : même réponse que « Réponse rapide » (votre brouillon du sujet, avec les citations sélectionnées), "
                + "mais rien ne s’ouvre si les citations n’ont pas pu être récupérées."
        case .hidden: "Pas de bouton de réponse : « Répondre » est dans le menu « … » du sujet, « Citer » dans le menu d’un message."
        }
    }
}

extension ThemeStyle {
    /// Picker label, as legacy (`themeStyleOptions`).
    var title: String {
        switch self {
        case .classic: "Classique"
        case .modern: "Moderne"
        }
    }
}
