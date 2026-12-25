import HFRModels
import SwiftUI

/// The legacy reading cues of a topic row, as pure rules: the unread-pages capsule, the "⚑ cur / max" footer and the row accent (#584).
enum TopicRowCues {
    /// The row accent: the super favourite's orange, or the flag's colour at a lower strength.
    enum Accent: Equatable {
        case superFavorite, yellowFlag, blueFlag, redFlag

        var color: Color {
            switch self {
            case .superFavorite: .orange
            case .yellowFlag: .yellow
            case .blueFlag: .blue
            case .redFlag: .red
            }
        }

        /// Multiplies `RowTint`'s strength: flags are quieter than the super favourite.
        var weight: Double { self == .superFavorite ? 1 : 0.6 }
    }

    /// Pages between the member's place and the end of the topic (legacy `unreadCount`); nil without a place in the topic or at 0.
    static func unreadPages(_ topic: TopicSummary) -> Int? {
        guard hasPlace(topic), let current = topic.currentPage, current > 0 else { return nil }
        let behind = topic.pageCount - current
        return behind > 0 ? behind : nil
    }

    /// The capsule a row draws: the pages behind the member's flag while the row shows its flag, none on a forum row HFR gave as read
    /// (`showUnreadBadge: hasFlag && !isViewedFromForumAtLoad`, `MainWindow.swift:733`; always in Favoris, `Favorites.swift:1130` @
    /// 87fe0d1c). Opening the row or a forum list's « Lu » leaves it.
    static func unreadBadge(_ topic: TopicSummary, showsFlag: Bool) -> Int? {
        showsFlag && topic.readState != .read ? unreadPages(topic) : nil
    }

    /// The row says where the member is in the topic: a flag link, or a favourites row, whose page comes from the link it opens, the
    /// last post's without a flag (`Classes/Favorite.m:163-199` @ 87fe0d1c; the parser leaves only those rows `.unknown`).
    private static func hasPlace(_ topic: TopicSummary) -> Bool { topic.flagPath != nil || topic.readState == .unknown }

    /// Whether the row says « Non lu » (VoiceOver): a forum row by its marker, a flags or favourites row by its
    /// flag link, the rule of the title weight (`FavoritesPresentation.isUnread`, #1827); `markedRead` clears it.
    static func announcesUnread(_ topic: TopicSummary, markedRead: Bool) -> Bool {
        guard !markedRead else { return false }
        switch topic.readState {
        case .unread: return true
        case .unknown: return FavoritesPresentation.isUnread(topic)
        case .read: return false
        }
    }

    /// The page of the footer "⚑ cur / max": the last one on a forum row HFR gave as read when the page loaded, flag or not
    /// (`isViewedFromForumAtLoad`, `MainWindow.swift:468-470` @ 87fe0d1c, #2053), else the member's page when it is known, within the
    /// topic and `showsFlag` (`:471-473`; `Favorites.swift:1102-1111`); nil leaves the page count.
    static func footerPage(_ topic: TopicSummary, showsFlag: Bool = true) -> Int? {
        if topic.readState == .read { return topic.pageCount }
        guard showsFlag, hasPlace(topic), let current = topic.currentPage, (1...topic.pageCount).contains(current) else { return nil }
        return current
    }

    /// "⚑ cur / max", with legacy's "≣" for a poll (legacy `footerLeft`, `pageLabel`).
    static func pageFooter(_ topic: TopicSummary, showsFlag: Bool = true) -> String? {
        footerPage(topic, showsFlag: showsFlag).map { "⚑\(topic.isPoll ? " \u{2263}" : "") \($0) / \(topic.pageCount)" }
    }

    /// Spoken form of `pageFooter`: "Sondage, page 3 sur 12" (the glyphs "⚑" and "≣" have no spoken name, #1161).
    static func spokenPageFooter(_ topic: TopicSummary, showsFlag: Bool = true) -> String? {
        guard let current = footerPage(topic, showsFlag: showsFlag) else { return nil }
        let page = "page \(current) sur \(topic.pageCount)"
        return topic.isPoll ? "Sondage, \(page)" : page.prefix(1).uppercased() + page.dropFirst()
    }

    /// Spoken name of a flag colour, for the row that shows it only as a tint.
    static func flagLabel(_ flag: TopicFlag?) -> String? {
        switch flag {
        case .yellow: "Favori"
        case .blue: "Drapeau"
        case .red: "Lu"
        case nil: nil
        }
    }

    /// Spoken form of the capsule.
    static func unreadPagesLabel(_ pages: Int) -> String {
        FrenchPlural.count(pages, "page non lue", "pages non lues")
    }

    /// Spoken form of a section header's count ("3 sujets"), which sits next to the title as a bare number.
    static func topicCountLabel(_ count: Int) -> String {
        FrenchPlural.count(count, "sujet", "sujets")
    }

    /// Spoken form of a clickable section title: the category name stays the label (a fixed label made every section read the same,
    /// #769) and the action is the hint.
    static func sectionTitleSpeech(_ title: String) -> (label: String, hint: String) {
        (label: title, hint: "Ouvrir le forum")
    }

    /// The row accent; the super favourite wins over the flag.
    static func accent(flag: TopicFlag?, isSuperFavorite: Bool) -> Accent? {
        if isSuperFavorite { return .superFavorite }
        switch flag {
        case .yellow: return .yellowFlag
        case .blue: return .blueFlag
        case .red: return .redFlag
        case nil: return nil
        }
    }
}
