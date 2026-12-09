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

    /// Pages between the member's flag and the end of the topic (legacy `unreadCount`); nil without a flag link (as `hasFlag`),
    /// a positive flag page or at 0.
    static func unreadPages(_ topic: TopicSummary) -> Int? {
        guard topic.flagPath != nil, let current = topic.currentPage, current > 0 else { return nil }
        let behind = topic.pageCount - current
        return behind > 0 ? behind : nil
    }

    /// The capsule a row draws: the pages behind the member's flag while the row shows its flag. « Lu » clears it on a row with no
    /// read marker (`.unknown`: flags and favourites, #1685), where it is the only unread mark; a forum row keeps it, as legacy
    /// (`showUnreadBadge: hasFlag && !isViewedFromForumAtLoad`, `MainWindow.swift:733`, unchanged by « Lu »).
    static func unreadBadge(_ topic: TopicSummary, showsFlag: Bool, markedRead: Bool) -> Int? {
        guard showsFlag, !(markedRead && topic.readState == .unknown) else { return nil }
        return unreadPages(topic)
    }

    /// Whether the row's title is drawn in the unread weight (semibold) rather than regular: legacy's `titleWeight: isVisited ? .regular :
    /// .semibold` (`Favorites.swift:1129`, `isVisited` = `isViewed || isLocallyViewedInApp || visitedURLs`, `:1091-1094` @ 87fe0d1c).
    /// A forum row is unread by its marker; a flags or favourites row (`.unknown`) while it has its flag link: legacy parses a row
    /// without one as viewed (`Favorite.m:163-172`), so a row caught up on its last page is bold too. Opening the row or « Lu »
    /// (`markedRead`) makes it regular until the next load, where legacy kept it through `visitedURLs`: a deliberate difference (#1711).
    static func isUnread(_ topic: TopicSummary, markedRead: Bool) -> Bool {
        guard !markedRead else { return false }
        switch topic.readState {
        case .unread: return true
        case .unknown: return topic.flagPath != nil
        case .read: return false
        }
    }

    /// Whether the row says « Non lu » (VoiceOver, the dense row's dot): a forum row by its marker, a flags or favourites row by its
    /// pages-behind capsule, the rule of « Non lus » (`FavoritesPresentation.isUnread`); `markedRead` clears it. Apart
    /// from the title weight (`isUnread`), which follows the flag link as legacy; #1827 decides the filter.
    static func announcesUnread(_ topic: TopicSummary, markedRead: Bool) -> Bool {
        guard !markedRead else { return false }
        switch topic.readState {
        case .unread: return true
        case .unknown: return FavoritesPresentation.isUnread(topic)
        case .read: return false
        }
    }

    /// "⚑ cur / max", with legacy's "≣" for a poll, when the flagged row's page is known and within the topic (legacy `pageLabel`).
    static func pageFooter(_ topic: TopicSummary) -> String? {
        guard topic.flagPath != nil, let current = topic.currentPage, current > 0, current <= topic.pageCount else { return nil }
        return "⚑\(topic.isPoll ? " \u{2263}" : "") \(current) / \(topic.pageCount)"
    }

    /// Spoken form of `pageFooter`: "Sondage, page 3 sur 12" (the glyphs "⚑" and "≣" have no spoken name, #1161).
    static func spokenPageFooter(_ topic: TopicSummary) -> String? {
        guard pageFooter(topic) != nil, let current = topic.currentPage else { return nil }
        let page = "page \(current) sur \(topic.pageCount)"
        return topic.isPoll ? "Sondage, \(page)" : page.prefix(1).uppercased() + page.dropFirst()
    }

    /// Spoken name of a flag colour, for the row that shows it only as a tint (the dense row's icon said the same words).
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

    /// The row accent; the super favourite wins over the flag, and the selected row keeps its accent over the light selection
    /// tint (#1073; the solid fill that hid it is gone).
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
