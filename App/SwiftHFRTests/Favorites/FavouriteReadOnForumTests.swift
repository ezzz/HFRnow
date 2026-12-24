import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
@testable import SwiftHFR
import Testing

/// « Lu » in Favoris also reads the topic's last page in the session, as legacy (`Favorites.swift:44-47, 102-115, 924-942`
/// @ 87fe0d1c, #675). Nothing here reaches HFR: the writer and the transport are scripted.
extension TopicRowActionsTests {
    private static let forum = "https://forum.hardware.fr"

    /// The rows of a captured favourites page, all with a last-page link.
    private func capturedRows() throws -> [TopicSummary] {
        let body = try LiveTopicPageSourceTests.capture("R10-favourites-owntopic1.html")
        let page = try FavoritesParser.parse(try #require(String(data: body, encoding: .utf8)))
        return page.sections.flatMap(\.topics)
    }

    @Test(arguments: [TopicSource.flagged, TopicSource.favorites])
    func luReadsTheRowsOwnLastPageLinkOnce(source: TopicSource) async throws {
        let writer = FakeFlagWriter()
        let rows = try capturedRows()
        let (model, _) = await favoritesList(rows, writer: writer, source: source)
        let topic = try #require(model.displayedGroups.flatMap(\.topics).first { model.canMarkRead($0) })
        let request = try #require(model.markRead(topic))
        #expect(!model.displayedGroups.flatMap(\.topics).contains(topic), "the row leaves at once, before the answer")
        await request.value
        #expect(writer.readPages.map(\.absoluteString) == [Self.forum + topic.lastPagePath])
        #expect(topic.lastPagePath.contains("page=\(topic.pageCount)&"))
        #expect(writer.removed.isEmpty && writer.added.isEmpty && writer.markedUnread.isEmpty)
        #expect(model.markRead(topic) == nil, "a row that left sends nothing again")
        #expect(writer.readPages.count == 1)
        #expect(model.actionFailure == nil)
    }

    @Test func openingAFavouriteDoesNotSendTheRequestOfLu() async throws {
        let writer = FakeFlagWriter()
        let rows = try capturedRows()
        let (model, _) = await favoritesList(rows, writer: writer)
        let topic = try #require(model.displayedGroups.flatMap(\.topics).first)
        model.markOpened(topic)
        #expect(writer.readPages.isEmpty)
    }

    @Test func aRowWithoutALastPageLinkOrLeavingTheForumSendsNothing() async {
        let writer = FakeFlagWriter()
        let actions = TopicFlagActions(writer: writer)
        await actions.markRead(TopicSummary(title: "Sujet", path: "/forum2.php?post=1"))
        await actions.markRead(TopicSummary(title: "Sujet", path: "/forum2.php?post=1", lastPagePath: "//example.com/a"))
        await actions.markRead(TopicSummary(title: "Sujet", path: "/forum2.php?post=1", lastPagePath: "https://example.com/a"))
        #expect(writer.readPages.isEmpty)
    }

    /// The live writer sends one plain GET and ignores a failure: no second try, nothing to report.
    @Test func theRequestIsOneGetAndAFailureIsIgnored() async throws {
        let transport = OfflineTransport()
        let page = try #require(URL(string: Self.forum + "/forum2.php?config=hfr.inc&cat=13&post=1&page=5"))
        await LiveTopicFlagWriter.readLastPage(page, through: transport)
        #expect(await transport.requests == [.get(page)])
    }
}

/// Records what is asked and answers that the device is offline.
private actor OfflineTransport: HTTPTransport {
    private(set) var requests: [HTTPRequest] = []

    func perform(_ request: HTTPRequest) async throws(NetworkError) -> HTTPResponse {
        requests.append(request)
        throw .offline
    }
}
