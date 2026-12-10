#if DEBUG
import Foundation
import HFRModels
import HFRNetwork
import HFRParsing
import HFRStorage
import Testing
@testable import SwiftHFR

/// #1826: the capture mode answers from local pages only, never reaches a host, and signs in without any credential.
struct CaptureModeTests {
    private static func get(_ text: String) throws -> HTTPRequest {
        let url = try #require(URL(string: text))
        return HTTPRequest.get(url)
    }

    // MARK: - The switch

    @Test func theLaunchArgumentSwitchesItOn() {
        #expect(CaptureMode.isRequested(arguments: ["SwiftHFR", "-captureMode"]))
        #expect(CaptureMode.isRequested(arguments: ["SwiftHFR"]) == false)
        #expect(CaptureMode.isRequested(arguments: ["SwiftHFR", "-captureModeX", "captureMode"]) == false)
    }

    // MARK: - No request leaves

    @Test(arguments: [
        "https://forum-images.hardware.fr/images/perso/user1.gif", "https://www.hardware.fr/", "https://example.com/",
        "http://forum.hardware.fr/", "https://forum.hardware.fr.example.com/", "https://giphy.com/v1/gifs/search"
    ])
    func everyOtherHostFailsWithoutAnExchange(_ address: String) async throws {
        let transport = CaptureTransport()
        let request = try Self.get(address)
        await #expect(throws: NetworkError.self) { try await transport.perform(request) }
        await #expect(throws: NetworkError.self) { try await transport.send(request) }
    }

    @Test func aWriteToTheForumIsNotServed() async throws {
        let url = try #require(URL(string: "https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive"))
        var request = HTTPRequest.get(url)
        request.method = .post
        let answer = try await CaptureTransport().perform(request)
        #expect(answer.statusCode == 404)
    }

    @Test func eachPageIsServedAtItsAddress() async throws {
        let shapes: [(String, CaptureTransport.Page)] = [
            ("https://forum.hardware.fr/", .home),
            ("https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1", .privateList),
            ("https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=13&subcat=0&page=1", .topicList),
            ("https://forum.hardware.fr/hfr/Discussions/liste_sujet-1.htm", .topicList),
            ("https://forum.hardware.fr/hfr/apple/notre-setup-bureau-sujet_9800101_1.htm", .topicPage),
            ("https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=25&post=9800101&page=1", .topicPage),
            ("https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=prive&post=3207958&page=1", .privateThread)
        ]
        for (address, page) in shapes {
            let request = try Self.get(address)
            #expect(CaptureTransport.page(for: request.url) == page, "\(address)")
            let answer = try await CaptureTransport().send(request)
            #expect(answer.decodedText().text == CaptureTransport.text(of: page), "\(address)")
        }
        let unknown = try Self.get("https://forum.hardware.fr/profilebdd.php?config=hfr.inc&pseudo=user2")
        let unknownAnswer = try await CaptureTransport().perform(unknown)
        #expect(unknownAnswer.statusCode == 404)
    }

    @Test func aTopicPageIsServedAtItsCanonicalAddress() async throws {
        let answer = try await CaptureTransport().send(
            try Self.get("https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=25&post=9800101&page=1")
        )
        #expect(answer.url == CaptureTransport.canonicalTopicURL)
    }

    // MARK: - The pages read through the app's own sources

    private static func fetcher() -> PageFetcher {
        let capture = CaptureTransport()
        return PageFetcher(session: capture, anonymous: capture)
    }

    @Test func theForumListComesFromTheFixtures() async throws {
        let capture = CaptureTransport()
        let source = LiveForumDataSource(fetcher: Self.fetcher(), transport: capture)
        let page = try await source.forumList()
        #expect(page.forums.count == 13)
        #expect(page.isLoggedIn)
        #expect(page.unreadPrivateMessages == 10)
    }

    @Test func theTopicListComesFromTheFixtures() async throws {
        let capture = CaptureTransport()
        let source = LiveForumDataSource(fetcher: Self.fetcher(), transport: capture)
        let page = try await source.topicList(path: "/hfr/Discussions/liste_sujet-1.htm", page: 1)
        #expect(page.topics.count == 10)
        #expect(page.topics.first?.title == "Le forum de 1997, vingt-neuf ans après")
    }

    @Test func theTopicPageComesFromTheFixtures() async throws {
        let topic = TopicID(category: .forum(25), topic: 9_800_101)
        let raw = try await Self.fetcher().topicPage(topic: topic, page: 1, as: .authenticated)
        let parsed = try TopicPageParser.parse(html: raw.page.text, pageURL: raw.page.finalURL.absoluteString)
        let authors = parsed.blocks.map { $0.author }
        #expect(authors == ["user2", "user3", "user1", "user4", "user2"])
        #expect(parsed.actions.count == parsed.blocks.count)
    }

    @Test func thePrivateMessagesComeFromTheFixtures() async throws {
        let raw = try await Self.fetcher().privateMessages()
        let list = try PrivateMessageListParser.parse(raw.text, pageURL: raw.finalURL.absoluteString)
        #expect(list.threads.count == 6)
        #expect(list.threads.first?.isGroup == true)
        #expect(list.threads.dropFirst().allSatisfy { !$0.isGroup })
    }

    @Test func theGroupThreadComesFromTheFixtures() async throws {
        let request = try HFREndpoint.privateThreadFirstPage(post: 3_207_958)
        let answer = try await CaptureTransport().send(request)
        let parsed = try TopicPageParser.parse(html: answer.decodedText().text, pageURL: answer.url.absoluteString)
        #expect(parsed.metadata.title == "Montage de samedi")
        let authors = parsed.blocks.map { $0.author }
        #expect(authors == ["user1", "user2", "user3"])
    }

    // MARK: - Nothing real in a page

    /// Every member position of the pages (post author, profile link, private message link, list cell) is a `userN` alias, and no page
    /// loads a remote avatar, a mood or a signature.
    @Test func noPageHoldsARealMemberOrAnAvatar() {
        for page in CaptureTransport.Page.allCases {
            let text = CaptureTransport.text(of: page)
            for match in text.matches(of: /(?:<b class="s2">|[?&;]pseudo=|[?&;]dest=)([^<&"]+)/) {
                #expect(match.1.wholeMatch(of: /user[0-9]+/) != nil, "\(page): \(match.1)")
            }
            #expect(!text.contains("hardware.fr/images/perso"), "\(page) loads an avatar")
            #expect(!text.contains("mesdiscussions-"), "\(page) loads an avatar")
            #expect(!text.contains("MoodStatus"), "\(page) has a mood")
            let tokens = text.matches(of: /name="hash_check" value="([^"]*)"/).map { $0.1 }
            #expect(tokens.allSatisfy { $0 == "REDACTED" }, "\(page) has a token")
        }
    }

    // MARK: - A simulated sign-in

    @MainActor
    @Test func theAccountIsSignedInWithoutAnyCredential() async throws {
        let accounts = AccountsModel.capture()
        await accounts.restore()
        #expect(accounts.current?.id == CaptureMode.accountName)
        #expect(accounts.currentSession != nil)
        let stored = try #require(try accounts.store.load().accounts.first)
        #expect(stored.pseudo == CaptureMode.accountName)
        #expect(stored.cookies.isEmpty)
        #expect(stored.hashCheck == nil)
        #expect(await accounts.forumSession.cookies().isEmpty)
        #expect(await accounts.forumSession.hashCheck == nil)
    }

    // MARK: - What the capture environment wires

    @MainActor
    @Test func theCaptureEnvironmentReadsFromTheFixturesAndOffersNothingThatSends() async throws {
        let environment = AppEnvironment.makeCapture(session: HFRSession(), accountName: CaptureMode.accountName)
        #expect(await environment.isLoggedIn())
        let forums = try await environment.dataSource.forumList()
        #expect(forums.forums.count == 13)
        #expect(environment.searchSource is UnavailableForumSearch)
        // The composer opens (#1878) but its writes never leave: `CaptureComposerTests`.
        #expect(environment.composer?.poster is CapturePoster)
        #expect(environment.flagActions == nil)
        #expect(environment.memberAvatars == nil)
        #expect(environment.qualityAlertsSource == nil)
        #expect(environment.reader.flagActions == nil)
        #expect(environment.reader.moderatorAlerts == nil)
        #expect(environment.reader.qualityAlerts == nil)
        // The reader's images go through the capture transport: a forum image host is refused locally.
        let image = try #require(URL(string: "https://forum-images.hardware.fr/images/perso/user1.gif"))
        await #expect(throws: NetworkError.self) { try await environment.reader.imageFetcher.transport.perform(.get(image)) }
    }

    @MainActor
    @Test func anEnvironmentOutsideCaptureModeIsNotSimulated() async {
        let environment = AppEnvironment.make(session: HFRSession(), accountName: CaptureMode.accountName)
        // The test process has no `-captureMode` argument.
        #expect(await environment.isLoggedIn() == false)
        #expect(environment.simulatesLogin == false)
    }
}
#endif
