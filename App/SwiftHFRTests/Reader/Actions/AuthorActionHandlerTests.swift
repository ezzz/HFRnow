import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// The author menu of the reader (issue #595): Profil and MP; Blacklist and Whitelist are LOT-118's handlers.
@MainActor
struct AuthorActionHandlerTests {
    private let profile = url("https://forum.hardware.fr/hfr/profil-1234.htm")
    private let mpLink = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&dest=user1")

    private func context(profile: URL?, mpLink: URL?, own: Bool = false) -> MessageMenuContext {
        MessageMenuContext(
            numreponse: 42, author: "auteur",
            actions: MessageActions(editURL: own ? url("https://forum.hardware.fr/message.php?cat=13&post=1&numreponse=42") : nil,
                                    profileURL: profile, privateMessageURL: mpLink),
            permalinkURL: nil
        )
    }

    @Test func theAuthorMenuOffersProfilAndMPOnly() {
        var opened: [URL] = []
        var targets: [NewMessageTarget] = []
        let registry = MessageActionRegistry([
            ProfileActionHandler { url, _ in opened.append(url) }, PrivateMessageActionHandler { targets.append($0) }
        ])
        #expect(registry.offers(.avatar) && !registry.offers(.message))
        let entries = registry.entries(for: context(profile: profile, mpLink: mpLink), source: .avatar)
        #expect(entries == [.profile, .privateMessage], "no Blacklist or Whitelist: LOT-118 owns them")
        #expect(opened.isEmpty && targets.isEmpty)
    }

    @Test func profilOpensTheLinkAndMPTheComposerTarget() async {
        var opened: [URL] = []
        var targets: [NewMessageTarget] = []
        let registry = MessageActionRegistry([
            ProfileActionHandler { url, _ in opened.append(url) }, PrivateMessageActionHandler { targets.append($0) }
        ])
        let context = context(profile: profile, mpLink: mpLink)
        #expect(await registry.perform(.profile, with: context))
        #expect(await registry.perform(.privateMessage, with: context))
        #expect(opened == [profile])
        #expect(targets.map(\.recipient) == ["auteur"] && targets.first?.formURL == mpLink)
    }

    @Test func entriesFollowTheMessagesLinks() {
        let registry = MessageActionRegistry([ProfileActionHandler { _, _ in }, PrivateMessageActionHandler { _ in }])
        #expect(registry.entries(for: context(profile: nil, mpLink: mpLink), source: .avatar) == [.privateMessage])
        #expect(registry.entries(for: context(profile: profile, mpLink: nil), source: .avatar) == [.profile])
        // Your own message has no MP entry (policy).
        #expect(registry.entries(for: context(profile: profile, mpLink: mpLink, own: true), source: .avatar) == [.profile])
    }

    @Test func aPrivateMessageLinkOffTheForumOrNotPrivateIsNotOffered() {
        let registry = MessageActionRegistry([PrivateMessageActionHandler { _ in }])
        let foreign = url("https://example.com/message.php?cat=prive&dest=user1")
        let notPrivate = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=1&numreponse=2")
        let insecure = url("http://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&dest=user1")
        for link in [foreign, notPrivate, insecure] {
            #expect(registry.entries(for: context(profile: nil, mpLink: link), source: .avatar).isEmpty, "\(link)")
        }
    }

    @Test func aProfileLinkThatIsNoProfileOffersNoProfil() {
        let registry = MessageActionRegistry([ProfileActionHandler { _, _ in }])
        let other = url("https://forum.hardware.fr/hfr/recherche/pseudo-user3.htm")
        #expect(registry.entries(for: context(profile: other, mpLink: nil), source: .avatar).isEmpty)
    }

    private func reader(profile: URL?) async -> TopicReaderModel {
        let mpLink = self.mpLink
        let pages = FakeTopicPages { _ in
            ReaderPage(
                topicID: readerTopic, title: "Sujet", currentPage: 1, maxPage: 1,
                messages: [ReaderMessage(
                    numreponse: 7, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                    dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>x</p>"),
                    actions: MessageActions(profileURL: profile, privateMessageURL: mpLink)
                )],
                pageURL: url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm")
            )
        }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic), page: 1), source: pages)
        await reader.onAppear()
        return reader
    }

    /// #652: with a profile link, a tap on the author opens the profile at once, with no menu (legacy `presentAvatarActionSheet`).
    @Test func theAvatarTapOpensTheProfileWhenTheMessageLinksToIt() async throws {
        var opened: [(URL, Int)] = []
        let reader = await reader(profile: profile)
        reader.install(MessageActionRegistry([
            ProfileActionHandler { opened.append(($0, $1.numreponse)) }, PrivateMessageActionHandler { _ in }
        ]))
        #expect(reader.hasAuthorMenus && !reader.hasMessageMenus)
        let token = try #require(reader.document?.token)
        await reader.openMenu(post: 7, source: .avatar, anchor: CGRect(x: 10, y: 20, width: 40, height: 40), token: token)
        #expect(reader.presentedMenu == nil)
        #expect(opened.map(\.0) == [profile] && opened.map(\.1) == [7])
        // A stale tap opens nothing.
        await reader.openMenu(post: 7, source: .avatar, token: token + 1)
        #expect(opened.count == 1)
    }

    /// #652, #2029: without a profile link, the author's sheet opens (legacy `avatarActionSheetState`, `MessagesView.swift:4415-4421`).
    @Test func theAvatarTapOpensTheAuthorSheetWithoutAProfileLink() async throws {
        var opened = 0
        let reader = await reader(profile: nil)
        reader.install(MessageActionRegistry([ProfileActionHandler { _, _ in opened += 1 }, PrivateMessageActionHandler { _ in }]))
        let token = try #require(reader.document?.token)
        let anchor = CGRect(x: 10, y: 20, width: 40, height: 40)
        await reader.openMenu(post: 7, source: .avatar, anchor: anchor, token: token)
        #expect(reader.authorSheet?.entries == [.privateMessage])
        #expect(opened == 0)
        reader.dismissMenu()
        #expect(reader.authorSheet == nil)
    }

    /// Legacy's sheet: Profil, MP, Whitelist, Blacklist (`MessagesView.swift:6345-6393` @ 87fe0d1c), titled with the pseudo.
    @Test func theAuthorSheetIsInLegacysOrder() {
        let entries: [MessageMenuAction] = [.privateMessage, .blocklist, .allowlist]
        #expect(AuthorActionSheet.ordered(entries).map(\.title) == ["MP", "Whitelist", "Blacklist"])
        #expect(AuthorActionSheet.ordered([.signInToBlock, .allowlist]) == [.allowlist, .signInToBlock])
        #expect(AuthorActionSheet.title(for: " auteur ") == "auteur" && AuthorActionSheet.title(for: " ") == "Auteur")
    }

    /// The message menu stays the callout: it opens no sheet.
    @Test func theMessageMenuOpensNoSheet() async throws {
        let reader = await reader(profile: nil)
        reader.install(MessageActionRegistry([LinkActionHandler(share: { _ in })]))
        reader.requestMenu(post: 7, source: .message, token: try #require(reader.document?.token))
        #expect(reader.presentedMenu != nil && reader.authorSheet == nil)
    }
}

/// What the reader says after the MP composer of the author menu or of the profile closes (`MessagesView.swift:3063-3070, 5179-5192` @
/// 87fe0d1c, #2034).
@MainActor
struct PrivateMessageClosedTests {
    @Test func aConfirmedMessageShowsLegacysToastAndLeavesThePageAlone() async {
        let pages = FakeTopicPages { target in readerPage(page: target.page) }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "", source: pages)
        await reader.onAppear()
        for reason in [ReplyComposerModel.CloseReason.keptDraft, .discardedDraft, .closedWithoutSaving] {
            reader.privateMessageDidClose(reason)
            #expect(reader.replyConfirmation == nil)
        }
        reader.privateMessageDidClose(.sent(newMessageConfirmed))
        #expect(reader.replyConfirmation == "Message privé envoyé")
        #expect(pages.requests.count == 1)
    }
}
