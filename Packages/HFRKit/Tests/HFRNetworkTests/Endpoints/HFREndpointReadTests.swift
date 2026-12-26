// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRNetwork

struct HFREndpointReadTests {
    private static let host = "https://forum.hardware.fr"
    /// The end of the query `R603d` was captured with.
    private static let r603dTail = "&trash=0&trash_post=0&moderation=0&new=0&nojs=0&subcatgroup=0"

    @Test func homeAndBackgroundCheck() throws {
        let home = try HFREndpoint.home()
        #expect(home.url.absoluteString == "\(Self.host)/")
        #expect(home.method == .get)
        #expect(home.timeout == RequestTimeout.standard)
        #expect(home.redirectPolicy == .follow)
        let check = try HFREndpoint.privateMessageCheck()
        #expect(check.url == home.url)
        #expect(check.timeout == RequestTimeout.background)
    }

    @Test(arguments: [
        (CategoryID.forum(13), TopicListFilter.all, 1,
         "/forum1.php?config=hfr.inc&cat=13&page=1&subcat=&owntopic=0"),
        (CategoryID.forum(13), TopicListFilter.flagged, 2,
         "/forum1.php?config=hfr.inc&cat=13&page=2&subcat=&owntopic=1"),
        (CategoryID.forum(1), TopicListFilter.read, 10,
         "/forum1.php?config=hfr.inc&cat=1&page=10&subcat=&owntopic=2"),
        (CategoryID.forum(32), TopicListFilter.favorites, 1,
         "/forum1.php?config=hfr.inc&cat=32&page=1&subcat=&owntopic=3")
    ])
    func topicList(category: CategoryID, filter: TopicListFilter, page: Int, expected: String) throws {
        let request = try HFREndpoint.topicList(category: category, filter: filter, page: page)
        #expect(request.url.absoluteString == Self.host + expected)
        #expect(request.method == .get)
        #expect(request.body == nil)
    }

    // R603d: the query a filtered sub-forum was captured with (meta `url`), byte for byte; the category keeps its short form.
    @Test(arguments: [
        (TopicListFilter.favorites, 432, 1, "/forum1.php?config=hfr.inc&cat=13&page=1&subcat=432&sondage=0&owntopic=3" + Self.r603dTail),
        (TopicListFilter.read, 433, 2, "/forum1.php?config=hfr.inc&cat=13&page=2&subcat=433&sondage=0&owntopic=2" + Self.r603dTail),
        (TopicListFilter.all, 0, 1, "/forum1.php?config=hfr.inc&cat=13&page=1&subcat=&owntopic=0")
    ])
    func topicListOfASubforum(filter: TopicListFilter, subcategory: Int, page: Int, expected: String) throws {
        let request = try HFREndpoint.topicList(category: .forum(13), subcategory: subcategory, filter: filter, page: page)
        #expect(request.url.absoluteString == Self.host + expected)
    }

    @Test func topicListOfASubforumIsTheCapturedR603dUrl() throws {
        let request = try HFREndpoint.topicList(category: .forum(13), subcategory: 432, filter: .favorites, page: 1)
        #expect(request.url.absoluteString == "https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=13&page=1&subcat=432"
            + "&sondage=0&owntopic=3&trash=0&trash_post=0&moderation=0&new=0&nojs=0&subcatgroup=0")
    }

    @Test func topicListDefaultsToFirstPageOfAllTopics() throws {
        let request = try HFREndpoint.topicList(category: .forum(25))
        #expect(request.url.absoluteString == "\(Self.host)/forum1.php?config=hfr.inc&cat=25&page=1&subcat=&owntopic=0")
    }

    @Test func topicListRefusesPrivateCategoryAndBadPages() {
        #expect(throws: NetworkError.self) { try HFREndpoint.topicList(category: .privateMessages) }
        #expect(throws: NetworkError.self) { try HFREndpoint.topicList(category: .forum(1), page: 0) }
        #expect(throws: NetworkError.self) { try HFREndpoint.topicList(category: .forum(1), page: -3) }
    }

    @Test(arguments: [
        (TopicListFilter.favorites, "/forum1f.php?owntopic=3"),
        (TopicListFilter.flagged, "/forum1f.php?owntopic=1"),
        // LOT-057: the URL of `R603e`, byte for byte.
        (TopicListFilter.read, "/forum1f.php?config=hfr.inc&owntopic=2&new=0&nojs=0")
    ])
    func favorites(filter: TopicListFilter, expected: String) throws {
        #expect(try HFREndpoint.favorites(filter: filter).url.absoluteString == Self.host + expected)
    }

    @Test func favoritesDefaultsToFavouritesAndRefusesAll() throws {
        #expect(try HFREndpoint.favorites().url.absoluteString == "\(Self.host)/forum1f.php?owntopic=3")
        #expect(throws: NetworkError.self) { try HFREndpoint.favorites(filter: .all) }
    }

    @Test func privateMessages() throws {
        #expect(try HFREndpoint.privateMessages().url.absoluteString == "\(Self.host)/forum1.php?config=hfr.inc&cat=prive&page=1")
        #expect(try HFREndpoint.privateMessages(page: 3).url.absoluteString == "\(Self.host)/forum1.php?config=hfr.inc&cat=prive&page=3")
        #expect(throws: NetworkError.self) { try HFREndpoint.privateMessages(page: 0) }
    }

    /// `W18`'s request, which legacy's MP list builds (`MPListView.swift:92-106` @ 87fe0d1c); a later page only changes `page`.
    @Test func markUnread() throws {
        let request = try HFREndpoint.markUnread(post: 3_207_033)
        #expect(request.url.absoluteString == "\(Self.host)/user/nonlu.php?config=hfr.inc&cat=prive&subcat=0&post=3207033&page=1"
            + "&p=1&sondage=0&owntopic=0&new=0")
        #expect(request.method == .get && request.body == nil && request.redirectPolicy == .doNotFollow)
        #expect(try HFREndpoint.markUnread(post: 7, page: 57).url.absoluteString.contains("&post=7&page=57&p=1&"))
        #expect(throws: NetworkError.self) { try HFREndpoint.markUnread(post: 0) }
        #expect(throws: NetworkError.self) { try HFREndpoint.markUnread(post: 7, page: 0) }
    }

    /// `R60a`'s URL, the legacy MPStorage read (`MPStorage.m:769-777`), never following a redirect.
    @Test func privateThreadFirstPage() throws {
        let request = try HFREndpoint.privateThreadFirstPage(post: 3_157_083)
        #expect(request.url.absoluteString == "\(Self.host)/forum2.php?config=hfr.inc&cat=prive&post=3157083&numreponse=0&page=1"
            + "&p=1&subcat=0&sondage=0&owntopic=0")
        #expect(request.redirectPolicy == .doNotFollow)
        #expect(throws: NetworkError.self) { try HFREndpoint.privateThreadFirstPage(post: 0) }
    }

    /// `R45b`'s URL template, the recipient percent-encoded.
    @Test func newPrivateMessageForm() throws {
        #expect(try HFREndpoint.newPrivateMessageForm(to: "MultiMP").url.absoluteString
            == "\(Self.host)/message.php?config=hfr.inc&cat=prive&sond=&p=1&subcat=&dest=MultiMP&subcatgroup=0")
        #expect(try HFREndpoint.newPrivateMessageForm(to: "a b&c").url.absoluteString.contains("dest=a%20b%26c&"))
        #expect(throws: NetworkError.self) { try HFREndpoint.newPrivateMessageForm(to: " ") }
    }

    @Test(arguments: [
        (EditProfilePage.hashAndAvatar, "/user/editprofil.php?config=hfr.inc&page=5"),
        (EditProfilePage.cookieRefresh, "/user/editprofil.php?config=hfr.inc&page=1")
    ])
    func editProfile(page: EditProfilePage, expected: String) throws {
        #expect(try HFREndpoint.editProfile(page: page).url.absoluteString == Self.host + expected)
    }

    @Test func publicProfile() throws {
        #expect(try HFREndpoint.publicProfile(memberID: 12345).url.absoluteString == "\(Self.host)/hfr/profil-12345.htm")
        #expect(throws: NetworkError.self) { try HFREndpoint.publicProfile(memberID: -1) }
    }

    @Test(arguments: [
        ("/forum2.php?config=hfr.inc&cat=13&post=42&page=2", "\(host)/forum2.php?config=hfr.inc&cat=13&post=42&page=2"),
        ("/hfr/Discussions/x-sujet_42_2.htm", "\(host)/hfr/Discussions/x-sujet_42_2.htm"),
        ("//forum.hardware.fr/hfr/ia/liste_sujet-1.htm", "https://forum.hardware.fr/hfr/ia/liste_sujet-1.htm"),
        ("https://forum.hardware.fr/hfr/ia/liste_sujet-1.htm", "https://forum.hardware.fr/hfr/ia/liste_sujet-1.htm"),
        ("  /forum1f.php?owntopic=3 ", "\(host)/forum1f.php?owntopic=3")
    ])
    func absoluteURLAcceptsForumLinks(href: String, expected: String) {
        #expect(HFREndpoint.absoluteURL(href: href)?.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "https://example.com/forum2.php", "ftp://forum.hardware.fr/", "javascript:alert(1)",
                      "https://forum.hardware.fr.evil.example/"])
    func absoluteURLRefusesOtherHosts(href: String) {
        #expect(HFREndpoint.absoluteURL(href: href) == nil)
    }

    /// #1200 P5, LESSONS 37: a forum link the session follows is never sent over plain `http`, whatever the page printed.
    @Test("#1200 P5: an absolute http link on the forum host is upgraded to https, an explicit default port dropped", arguments: [
        ("http://forum.hardware.fr/hfr/ia/liste_sujet-1.htm", "https://forum.hardware.fr/hfr/ia/liste_sujet-1.htm"),
        (
            "HTTP://Forum.Hardware.fr/forum2.php?config=hfr.inc&cat=13&post=42",
            "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=42"
        ),
        ("http://forum.hardware.fr:80/forum1.php?cat=prive&page=2", "https://forum.hardware.fr/forum1.php?cat=prive&page=2"),
        ("https://forum.hardware.fr:443/hfr/x.htm#bas", "https://forum.hardware.fr/hfr/x.htm#bas")
    ])
    func absoluteURLUpgradesHTTPOnTheForumHost(href: String, expected: String) {
        let url = HFREndpoint.absoluteURL(href: href)
        #expect(url?.absoluteString == expected)
        #expect(url?.scheme == "https")
        #expect(url?.port == nil)
    }

    @Test("#1200 P5: a forum link on another port, or with user info, is refused", arguments: [
        "http://forum.hardware.fr:8080/forum2.php", "https://forum.hardware.fr:8443/forum2.php", "https://forum.hardware.fr:80/x",
        "//forum.hardware.fr:81/x", "https://user@forum.hardware.fr/forum2.php", "http://user:pass@forum.hardware.fr/forum2.php"
    ])
    func absoluteURLRefusesOtherPorts(href: String) {
        #expect(HFREndpoint.absoluteURL(href: href) == nil)
    }
}
