import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// The reader document: untrusted values escaped, content inserted as body markup only, nothing remote.
struct TopicHTMLBuilderTests {
    private func message(
        author: String = "auteur", content: MessageContent = MessageContent(html: "<p>Bonjour</p>"), continuation: Bool = false
    ) -> ReaderMessage {
        ReaderMessage(
            numreponse: 42, author: author, isDeleted: false, isContinuation: continuation, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: content
        )
    }

    private func edited(_ message: ReaderMessage, note: String) -> ReaderMessage {
        var message = message
        message.editNote = note
        return message
    }

    private func page(_ messages: [ReaderMessage], title: String = "Sujet") -> ReaderPage {
        ReaderPage(topicID: readerTopic, title: title, currentPage: 1, maxPage: 1, messages: messages)
    }

    @Test func theFlagMessageIsFollowedByTheLegacySeparatorUnlessLast() {
        let loaded = readerPage(page: 3)
        let flagged = TopicHTMLBuilder.document(for: loaded, token: 1, separatorAfter: 300)
        #expect(flagged.components(separatedBy: "<div class=\"separator1\"></div>").count == 2)
        let line = flagged.range(of: "<div class=\"separator1\">")?.lowerBound
        #expect(line.map { flagged[..<$0].contains("id=\"t300\"") && !flagged[..<$0].contains("id=\"t301\"") } == true)
        #expect(!TopicHTMLBuilder.document(for: loaded, token: 1, separatorAfter: 301).contains("separator1"))
        #expect(!TopicHTMLBuilder.document(for: loaded, token: 1).contains("separator1"))
    }

    @Test func injectedValuesAreEscaped() {
        let hostile = "<script>alert(1)</script>\"' onmouseover=x"
        let html = TopicHTMLBuilder.document(
            for: page([edited(message(author: hostile), note: hostile)], title: hostile), token: 1
        )
        #expect(!html.contains("<script"))
        #expect(!html.contains("\"' onmouseover"))
        #expect(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;&quot;&#39; onmouseover=x"))
    }

    @Test func contentIsInsertedAsBodyMarkup() {
        let content = MessageContent(html: "<p>Un <b>gras</b> &amp; <a href=\"https://example.com/\">lien</a></p>")
        let html = TopicHTMLBuilder.document(for: page([message(content: content)]), token: 1)
        #expect(html.contains("<div class=\"content\"><p>Un <b>gras</b> &amp; <a href=\"https://example.com/\">lien</a></p></div>"))
        let head = html.components(separatedBy: "<body").first ?? ""
        #expect(!head.contains("gras"))
    }

    @Test func theDocumentAllowsNothingRemote() {
        let html = TopicHTMLBuilder.document(for: page([message()]), token: 7)
        let csp = TopicHTMLBuilder.contentSecurityPolicy
        #expect(csp.contains("default-src 'none'"))
        #expect(csp.contains("script-src 'none'"))
        #expect(csp.contains("img-src hfrreader:;"))
        #expect(!csp.contains("http"))
        #expect(html.contains("<meta http-equiv=\"Content-Security-Policy\" content=\"\(csp)\">"))
        #expect(html.contains("<meta name=\"referrer\" content=\"no-referrer\">"))
        #expect(html.contains("data-token=\"7\""))
        #expect(!html.contains("<script"))
        #expect(html.firstMatch(of: /\son[a-z]+\s*=/) == nil)
    }

    @Test func signaturesFollowTheSetting() {
        let content = MessageContent(html: "<p>corps</p>", signatureHTML: "<i>ma signature</i>")
        let hidden = TopicHTMLBuilder.document(for: page([message(content: content)]), token: 1)
        #expect(!hidden.contains("ma signature"))
        let shown = TopicHTMLBuilder.document(
            for: page([message(content: content)]), token: 1, options: ReaderRenderOptions(showsSignatures: true)
        )
        #expect(shown.contains("<div class=\"signature\"><i>ma signature</i></div>"))
    }

    @Test func onlyTheOriginalMessageCarriesTheAnchor() {
        let html = TopicHTMLBuilder.document(for: page([message(continuation: true), message()]), token: 1)
        #expect(html.components(separatedBy: "id=\"t42\"").count == 2)
        // #1678: the copied block opens with HFR's own bold line (message content); the builder adds none of its own.
        #expect(!html.contains("continuation-note"))
        #expect(!html.contains("Reprise du message précédent"))
    }

    @Test func trailersAndAvatar() {
        var trailed = edited(message(), note: "auteur le 27-10-2026")
        trailed.quotedByCount = 3
        trailed.avatarURL = url("https://forum-images.hardware.fr/a.png")
        let html = TopicHTMLBuilder.document(for: page([trailed]), token: 1)
        #expect(html.contains("<p>édité par auteur le 27-10-2026</p>"))
        #expect(!html.contains("Message édité"))
        #expect(html.contains("<span class=\"quoted-bubble\" role=\"img\" aria-label=\"Message cité 3 fois\">Cité 3×</span>"))
        // The count is a pill now (#1039, #1561): the text line of before is gone.
        #expect(!html.contains("<p>Message cité"))
        #expect(html.contains("<img class=\"avatar\" src=\"https://forum-images.hardware.fr/a.png\" alt=\"\">"))
    }

    @Test func aMessageNeverQuotedHasNoBubble() {
        var quiet = message()
        quiet.quotedByCount = 0
        #expect(!TopicHTMLBuilder.document(for: page([quiet]), token: 1).contains("quoted-bubble"))
        quiet.quotedByCount = nil
        #expect(!TopicHTMLBuilder.document(for: page([quiet]), token: 1).contains("quoted-bubble"))
        #expect(!TopicHTMLBuilder.document(for: page([quiet]), token: 1).contains("<footer class=\"trailer\">"))
    }

    /// The quote view the bubble opens (`R353a`'s `div.edited` link, anonymized ids).
    private static let quotingLink = "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&subcat=433&post=28563&page=1&p=1"
        + "&sondage=&owntopic=&trash=&trash_post=&print=&numreponse=35632185&quote_only=1&new=0&nojs=0"

    /// Port of `LinkItem.m:237-238` @ 87fe0d1c, with its link (#1039, capture `R126a`): the bubble is a button for VoiceOver that
    /// names what it opens, and the href is the link HFR wrote (escaped).
    @Test func theBubbleIsALinkToTheQuoteViewWhenTheAppCanOpenIt() {
        var cited = message()
        cited.quotedByCount = 3
        cited.quotedByURL = url(Self.quotingLink)
        let html = TopicHTMLBuilder.document(for: page([cited]), token: 1)
        let href = Self.quotingLink.replacingOccurrences(of: "&", with: "&amp;")
        let expected = "<a class=\"quoted-bubble\" role=\"button\" href=\"\(href)\""
            + " aria-label=\"Voir les 3 messages qui citent celui-ci\">Cité 3×</a>"
        #expect(html.contains(expected))
        #expect(!html.contains("<span class=\"quoted-bubble\""))
    }

    @Test func theLabelOfASingleQuoterIsSingular() {
        var cited = message()
        cited.quotedByCount = 1
        cited.quotedByURL = url(Self.quotingLink)
        let html = TopicHTMLBuilder.document(for: page([cited]), token: 1)
        #expect(html.contains("aria-label=\"Voir le message qui cite celui-ci\">Cité 1×</a>"))
    }

    /// No link, or one the app does not open (another host, another view): the count stays inert text, never an anchor the reader
    /// would hand to the browser.
    @Test(arguments: [nil, "https://example.org/forum2.php?config=hfr.inc&cat=13&post=5&numreponse=9&quote_only=1",
                      "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=5&numreponse=9"])
    func otherwiseTheBubbleIsInert(link: String?) {
        var cited = message()
        cited.quotedByCount = 1
        cited.quotedByURL = link.map(url)
        let html = TopicHTMLBuilder.document(for: page([cited]), token: 1)
        #expect(html.contains("aria-label=\"Message cité 1 fois\">Cité 1×</span>"))
        #expect(!html.contains("quote_only"))
        #expect(!html.contains("<a class=\"quoted-bubble\""))
    }

    @Test func aVideoIsAPlaceholderThatNamesNoProviderURL() {
        let embed = MessageEmbed(
            provider: .vimeo, sourceURL: url("https://vimeo.com/123"),
            embedURL: url("https://player.vimeo.com/video/123")
        )
        let html = TopicHTMLBuilder.document(
            for: page([message(content: MessageContent(html: "<p>v</p>", embeds: [embed]))]), token: 1
        )
        #expect(html.contains("<button type=\"button\" class=\"video\" data-post=\"42\" data-video=\"0\""))
        #expect(!html.contains("player.vimeo.com"))
        #expect(!html.contains("<iframe"))
    }

    /// #1564: YouTube never gets LOT-108's placeholder, whatever the embed list holds; another provider's keeps its own index.
    @Test func aYouTubeEmbedGetsNoPlaceholderAndTheOthersKeepTheirIndex() {
        let youtube = MessageEmbed(
            provider: .youtube, sourceURL: url("https://www.youtube.com/watch?v=abc"),
            embedURL: url("https://www.youtube.com/embed/abc")
        )
        let vimeo = MessageEmbed(
            provider: .vimeo, sourceURL: url("https://vimeo.com/123"), embedURL: url("https://player.vimeo.com/video/123")
        )
        let alone = TopicHTMLBuilder.document(
            for: page([message(content: MessageContent(html: "<p>v</p>", embeds: [youtube]))]), token: 1
        )
        #expect(!alone.contains("class=\"video\"") && !alone.contains("class=\"videos\""))
        let both = TopicHTMLBuilder.document(
            for: page([message(content: MessageContent(html: "<p>v</p>", embeds: [youtube, vimeo]))]), token: 1
        )
        #expect(both.contains("data-post=\"42\" data-video=\"1\""))
        #expect(!both.contains("data-video=\"0\"") && !both.contains("Vidéo YouTube"))
    }

    // MARK: Avatar and monogram (issue #595)

    @Test func aMemberWithoutAvatarGetsAMonogramNotAnImage() {
        var mute = message()
        mute.author = "Jean-Claude"
        let html = TopicHTMLBuilder.document(for: page([mute]), token: 1)
        #expect(html.contains("class=\"avatar avatar-default\""))
        #expect(html.contains(">JC</span>"))
        #expect(!html.contains("<img class=\"avatar\""))
        #expect(!html.contains("has-image"))
        // Local markup only: no URL, no script, so the CSP has nothing to allow.
        #expect(!html.contains("<script"))
    }

    @Test func theMonogramColoursAreTheMPListsAndStable() {
        var mute = message()
        mute.author = "auteur"
        let mark = Monogram(pseudo: "auteur")
        let expected = "--mono-light:\(Monogram.hex(mark.background(dark: false)));--mono-dark:\(Monogram.hex(mark.background(dark: true)))"
        let first = TopicHTMLBuilder.document(for: page([mute]), token: 1)
        #expect(first.contains(expected))
        #expect(first.contains("style=\"--mono-light:#"))
        #expect(first == TopicHTMLBuilder.document(for: page([mute]), token: 1))
    }

    @Test func thePseudoIsEscapedInTheAvatarLabelAndTheMonogram() {
        var odd = message()
        odd.author = "a\"><img src=x>"
        let html = TopicHTMLBuilder.avatar(of: odd, opensMenu: true)
        #expect(!html.contains("<img src=x>"))
        // The avatar button repeats the author button: assistive technologies skip it (LOT-163), so it carries no label.
        #expect(html.contains("aria-hidden=\"true\" tabindex=\"-1\">") && !html.contains("aria-label"))
        let document = TopicHTMLBuilder.document(for: page([odd]), token: 1, options: ReaderRenderOptions(showsAuthorMenus: true))
        #expect(document.contains("menu\">a&quot;&gt;&lt;img src=x&gt;</button>"))
        #expect(!document.contains("<img src=x>"))
    }

    /// LOT-163: the author is the message's heading, so the web rotor's headings step from message to message.
    @Test func theAuthorIsTheLevelTwoHeadingOfEachMessage() {
        let heading = "<span class=\"byline\" role=\"heading\" aria-level=\"2\">"
        let plain = TopicHTMLBuilder.document(for: page([message(), message()]), token: 1)
        #expect(plain.components(separatedBy: heading + "<span class=\"author\">").count == 3)
        let menus = TopicHTMLBuilder.document(for: page([message()]), token: 1, options: ReaderRenderOptions(showsAuthorMenus: true))
        #expect(menus.contains(heading + "<button type=\"button\" class=\"author menu-author\""))
        #expect(menus.contains("aria-haspopup=\"menu\">auteur</button></span>"))
    }

    /// #652: an author whose message links to the profile opens it, not a menu, so the button announces no menu.
    @Test func anAuthorWithAProfileLinkAnnouncesNoMenu() {
        var linked = message()
        linked.actions = MessageActions(profileURL: url("https://forum.hardware.fr/hfr/profil-1234.htm"))
        let html = TopicHTMLBuilder.document(for: page([linked]), token: 1, options: ReaderRenderOptions(showsAuthorMenus: true))
        #expect(html.contains("data-menu=\"avatar\" data-post=\"42\">auteur</button></span>"))
        #expect(!html.contains("aria-haspopup=\"menu\">auteur</button>"))
    }

    /// Issue #820: the page carries the app's one floating gap (8 points), which the stylesheet puts under the last message.
    @Test func thePageCarriesTheSharedFloatingGap() {
        #expect(FloatingSpacing.gap == 8)
        let html = TopicHTMLBuilder.document(for: page([message()]), token: 1)
        #expect(html.contains("<html lang=\"fr\" data-token=\"1\" style=\"--floating-gap: 8px\">"))
    }

    @Test func theMessageMenuButtonAnnouncesAMenu() {
        let html = TopicHTMLBuilder.document(for: page([message()]), token: 1, options: ReaderRenderOptions(showsMessageMenus: true))
        #expect(html.contains("aria-haspopup=\"menu\" aria-label=\"Actions du message de auteur\"><svg class=\"plus\""))
    }

    @Test func theAvatarIsTheAuthorMenuButtonWithOrWithoutPicture() {
        let options = ReaderRenderOptions(showsAuthorMenus: true)
        var withImage = message()
        withImage.avatarURL = url("https://forum-images.hardware.fr/a.png")
        let withHTML = TopicHTMLBuilder.document(for: page([withImage]), token: 1, options: options)
        #expect(withHTML.contains("class=\"avatar-wrap has-image menu-avatar\" data-menu=\"avatar\" data-post=\"42\""))
        #expect(withHTML.contains("<button type=\"button\" class=\"avatar-wrap"))
        #expect(withHTML.contains("<img class=\"avatar\" src=\"https://forum-images.hardware.fr/a.png\" alt=\"\"></button>"))
        let without = TopicHTMLBuilder.document(for: page([message()]), token: 1, options: options)
        #expect(without.contains("class=\"avatar-wrap menu-avatar\" data-menu=\"avatar\" data-post=\"42\""))
        // Menus off: the avatar is plain markup.
        let off = TopicHTMLBuilder.document(for: page([withImage]), token: 1)
        #expect(!off.contains("data-menu") && off.contains("<span class=\"avatar-wrap has-image\">"))
    }
}

/// The message menu buttons of LOT-087.
struct TopicHTMLBuilderMenuTests {
    private func page(continuation: Bool = false) -> ReaderPage {
        ReaderPage(
            topicID: readerTopic, title: "Sujet", currentPage: 2, maxPage: 2,
            messages: [
                ReaderMessage(
                    numreponse: 42, author: "<b>x</b>", isDeleted: false, isContinuation: continuation, avatarURL: nil,
                    dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>a</p>")
                )
            ]
        )
    }

    @Test func buttonsAreOffByDefault() {
        let html = TopicHTMLBuilder.document(for: page(), token: 1)
        #expect(!html.contains("data-menu"))
        #expect(html.contains("<span class=\"author\">"))
    }

    @Test func eachMessageGetsAMenuButtonAndATappableAuthorWithEscapedText() {
        let options = ReaderRenderOptions(showsMessageMenus: true, showsAuthorMenus: true)
        let html = TopicHTMLBuilder.document(for: page(), token: 1, options: options)
        #expect(html.contains("data-menu=\"message\" data-post=\"42\""))
        #expect(html.contains("data-menu=\"avatar\" data-post=\"42\""))
        #expect(html.contains("&lt;b&gt;x&lt;/b&gt;"))
        #expect(!html.contains("<b>x</b>"))
    }

    @Test func theContinuationCopyHasNoMenu() {
        let options = ReaderRenderOptions(showsMessageMenus: true, showsAuthorMenus: true)
        let html = TopicHTMLBuilder.document(for: page(continuation: true), token: 1, options: options)
        #expect(!html.contains("data-menu"))
    }

    @Test func theTwoMenusAreDrawnIndependently() {
        let messageOptions = ReaderRenderOptions(showsMessageMenus: true)
        let messageOnly = TopicHTMLBuilder.document(for: page(), token: 1, options: messageOptions)
        #expect(messageOnly.contains("data-menu=\"message\"") && !messageOnly.contains("data-menu=\"avatar\""))
        #expect(messageOnly.contains("<span class=\"author\">"))
        let authorOnly = TopicHTMLBuilder.document(for: page(), token: 1, options: ReaderRenderOptions(showsAuthorMenus: true))
        #expect(authorOnly.contains("data-menu=\"avatar\"") && !authorOnly.contains("data-menu=\"message\""))
    }
}
