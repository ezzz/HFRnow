import Foundation
import HFRModels
@testable import SwiftHFR

/// #1606: the invented content of the App Store screenshots. Only `userN` pseudos, made-up titles and posts; nothing comes from
/// the forum. The category ids are the real ones so each row gets the app's own bundled icon (`ForumCategoryIcon`).
enum AppStoreFixtures {
    /// One Catégories row: title, HFR category id, number of sub-forums.
    struct Category {
        let title: String
        let id: Int
        let subforums: Int
    }

    static let categories: [Category] = [
        Category(title: "Hardware", id: 1, subforums: 15), Category(title: "Hardware - Périphériques", id: 16, subforums: 8),
        Category(title: "Ordinateurs portables", id: 15, subforums: 8),
        Category(title: "Overclocking, Cooling & Modding", id: 2, subforums: 6),
        Category(title: "Electronique, domotique, DIY", id: 30, subforums: 7),
        Category(title: "Technologies Mobiles", id: 23, subforums: 10), Category(title: "Video & Son", id: 3, subforums: 4),
        Category(title: "Photo numérique", id: 14, subforums: 10), Category(title: "Jeux Video", id: 5, subforums: 7)
    ]

    /// One topic row: title, last poster, minutes since the last post, last page, unread pages.
    struct Topic {
        let title: String
        let poster: String
        let minutesAgo: Double
        let page: Int
        let unreadPages: Int
    }

    static let topics: [Topic] = [
        Topic(title: "[Topic unique] Lampes de poche : toujours plus de lumens",
              poster: "user7", minutesAgo: 4, page: 1997, unreadPages: 12),
        Topic(title: "Le topic pizza : pâte, four et ananas (interdit)", poster: "user3", minutesAgo: 9, page: 842, unreadPages: 5),
        Topic(title: "TALMMQSAR : la réouverture", poster: "user12", minutesAgo: 11, page: 27, unreadPages: 31),
        Topic(title: "[Topic unique] Swift 6.2 et SwiftUI", poster: "user2", minutesAgo: 26, page: 62, unreadPages: 0),
        Topic(title: "Claviers mécaniques : le clic de trop", poster: "user9", minutesAgo: 60, page: 314, unreadPages: 3),
        Topic(title: "Vos bureaux, vos setups (photos)", poster: "user5", minutesAgo: 120, page: 127, unreadPages: 0),
        Topic(title: "[TU] Café : moulins, machines et mousse", poster: "user1", minutesAgo: 180, page: 451, unreadPages: 0),
        Topic(title: "iPhone Duo : plié, déplié, replié", poster: "user8", minutesAgo: 300, page: 18, unreadPages: 2),
        Topic(title: "Le topic des topics qui manquent", poster: "user4", minutesAgo: 1_440, page: 9, unreadPages: 0),
        Topic(title: "[TU] Domotique : la maison qui répond", poster: "user6", minutesAgo: 1_500, page: 203, unreadPages: 0),
        Topic(title: "Écrans OLED : burn-in ou pas burn-in ?", poster: "user10", minutesAgo: 1_600, page: 77, unreadPages: 0)
    ]

    /// The category list page: each category with `subforums` sub-forum links.
    static func forumPage() -> ForumListPage {
        ForumListPage(forums: categories.map { category in
            ForumCategory(
                categoryID: .forum(category.id), title: category.title, path: "/hfr/cat\(category.id)/liste_sujet-1.htm",
                subforums: (1...category.subforums).map { ForumLink(title: "Sous-forum \($0)", path: "/hfr/cat\(category.id)/s\($0).htm") }
            )
        })
    }

    /// Topic `index` (0-based) as a row of a flagged list: the unread pages sit between the flag page and the last one.
    static func summary(_ index: Int, category: Int = 13) -> TopicSummary {
        let topic = topics[index]
        let number = 28_500 + index
        var summary = TopicSummary(
            topicID: TopicID(category: .forum(category), topic: number), title: topic.title, path: "/t\(number)",
            pageCount: topic.page,
            lastPost: LastPost(
                author: topic.poster, path: "/t\(number)#bas", date: Date.now.addingTimeInterval(-topic.minutesAgo * 60)
            ),
            starterOrInterlocutors: "user1",
            flagPath: "/f\(number)", currentPage: topic.page - topic.unreadPages,
            readState: topic.unreadPages > 0 ? .unread : .read
        )
        summary.repliesCount = topic.page * 40
        return summary
    }

    /// The first `count` topics as one Favoris section.
    static func favorites(_ count: Int) -> FavoritesPage {
        FavoritesPage(sections: [
            FavoriteSection(
                forum: ForumLink(title: "Hardware & Discussions", path: "/d"), categoryID: .forum(13),
                topics: (0..<count).map { summary($0) }
            )
        ])
    }

    /// One post of a reader page: pseudo, minutes before now (the date is written as HFR writes it, so it agrees with the list's
    /// relative dates), body HTML (a quote is HFR's `oldcitation` table).
    struct Post {
        let author: String
        let minutesAgo: Double
        let html: String
    }

    private static func quote(_ author: String, _ text: String) -> String {
        """
        <div class="container"><table class="oldcitation"><tr class="none"><td><b class="s1">\(author) a écrit :</b>\
        <hr size="1" /><p>\(text)</p><hr size="1" /></td></tr></table></div>
        """
    }

    /// The lamp topic's last page (page 1997 of 1997); its last post is the list row's, user7 4 minutes ago.
    static let lampPosts: [Post] = [
        Post(author: "user7", minutesAgo: 9,
             html: "<p>Reçue ce matin : 4\u{202F}000 lumens, de quoi éclairer le fond du jardin et le voisin avec.</p>"),
        Post(author: "user3", minutesAgo: 8,
             html: quote("user7", "4\u{202F}000 lumens, de quoi éclairer le fond du jardin")
                + "<p>Et l'autonomie en mode turbo ? Parce que 4\u{202F}000 lumens pendant douze secondes…</p>"),
        Post(author: "user12", minutesAgo: 6, html: "<p>Douze secondes, mais <b>quelles</b> secondes.</p>"),
        Post(author: "user1", minutesAgo: 5,
             html: "<p>Je note pour la liste de Noël. Elle rentre dans une poche, au moins ?</p>"),
        Post(author: "user7", minutesAgo: 4, html: "<p>Elle rentre. Dans une grande poche.</p>")
    ]

    /// The pizza topic's last page; its last post is the list row's, user3 9 minutes ago.
    static let pizzaPosts: [Post] = [
        Post(author: "user3", minutesAgo: 15,
             html: "<p>Pâte à 65\u{202F}% d'hydratation, 48\u{202F}h au frigo. Résultat ce soir.</p>"),
        Post(author: "user5", minutesAgo: 14,
             html: quote("user3", "Résultat ce soir.") + "<p>Photos ou ça n'a pas eu lieu.</p>"),
        Post(author: "user8", minutesAgo: 12,
             html: "<p>Rappel du premier post : l'ananas reste interdit sur ce topic.</p>"),
        Post(author: "user2", minutesAgo: 10,
             html: "<p>Four à 450\u{202F}°C, 90 secondes. Je ne reviendrai pas en arrière.</p>"),
        Post(author: "user3", minutesAgo: 9, html: "<p>Photos dans l'heure, promis.</p>")
    ]

    /// A date as HFR's post headers write it (Paris time).
    private static func dateText(minutesAgo: Double) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.timeZone = TimeZone(identifier: "Europe/Paris")
        formatter.dateFormat = "dd-MM-yyyy 'à' HH:mm:ss"
        return formatter.string(from: Date.now.addingTimeInterval(-minutesAgo * 60))
    }

    /// A reader page of `posts`, the last of `lastPage` pages.
    static func readerPage(topic: TopicID, title: String, lastPage: Int, posts: [Post]) -> ReaderPage {
        ReaderPage(
            topicID: topic, title: title, currentPage: lastPage, maxPage: lastPage,
            messages: posts.enumerated().map { index, post in
                ReaderMessage(
                    numreponse: 1_000 + index, author: post.author, isDeleted: false, isContinuation: false, avatarURL: nil,
                    dateText: dateText(minutesAgo: post.minutesAgo), editNote: nil, quotedByCount: nil,
                    content: MessageContent(html: post.html)
                )
            }
        )
    }
}
