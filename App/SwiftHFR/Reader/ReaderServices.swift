import Foundation

// Out of TopicReaderView.swift, which reached SwiftLint's file length with LOT-135's two fields.
/// What the reader shares across pages: the image client, the settings it reads and the position recorder.
struct ReaderServices: Sendable {
    /// Images through the cookie-less client.
    let imageFetcher: ReaderImageFetcher
    /// Image mode and display choices.
    let settings: ReaderSettings
    /// Public profiles opened from a link (LOT-116), fetched with the account's session (#1363).
    let profiles: any UserProfileSource
    /// Flag writes of the current account, for "Favoris" (LOT-125) and "Marquer comme non lu" (LOT-127); nil when logged out.
    var flagActions: TopicFlagActions?
    /// The blocklist of the current account and the allowlist (LOT-118): the BL / WL menu entries, the profile buttons and the
    /// editors of Réglages edit them through it; nil in previews.
    var pseudoLists: PseudoListManager?
    /// The app's smiley favourites of the current account, for a profile's smileys (#1704); nil when logged out.
    var smileyFavorites: SmileyFavoritesAccess?
    /// The moderator alerts of the current account (LOT-135); nil when logged out.
    var moderatorAlerts: (any ModeratorAlerting)?
    /// « AQ » of the message menu (LOT-134); nil when logged out, in previews, or without an AQ address.
    var qualityAlerts: QualityAlertServices?
    /// The moderation address of the mail fallback, injected at build time (Q-10); nil when the build carries none.
    var moderatorAlertMail: String?
}
