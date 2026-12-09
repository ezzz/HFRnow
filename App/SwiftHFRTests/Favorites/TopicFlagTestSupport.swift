import Foundation
import HFRClient
import HFRModels
import HFRNetwork
@testable import SwiftHFR

/// A scripted flag writer: records each write and answers what its handlers say; nothing reaches HFR.
final class FakeFlagWriter: TopicFlagWriting, @unchecked Sendable {
    typealias RemoveHandler = @Sendable (TopicID) async throws(TopicFlagError) -> TopicFlagResult
    typealias AddHandler = @Sendable (URL) async throws(TopicFlagError) -> TopicFlagResult
    typealias ListAddHandler = @Sendable (TopicID, Int) async throws(TopicFlagError) -> TopicFlagResult

    private let lock = NSLock()
    private var removals: [TopicID] = []
    private var additions: [URL] = []
    private var unreadLinks: [URL] = []
    private var listAdditions: [ListAddition] = []
    private var listAdditionPaths: [String?] = []
    var removeHandler: RemoveHandler = { topic in confirmed(.removeFavoriteFromList, topic, "Drapeaux effacés avec succès") }
    var addHandler: AddHandler = { _ in
        confirmed(.addFavorite, TopicID(category: .forum(13), topic: 1), "Favori positionné avec succès")
    }
    var listAddHandler: ListAddHandler = { topic, _ in confirmed(.addFavorite, topic, "Favori positionné avec succès") }
    var unreadHandler: AddHandler = { _ in
        confirmed(.markUnread, TopicID(category: .privateMessages, topic: 1), "Le message a été marqué comme non lu avec succès")
    }

    /// Topics whose removal was sent, in order.
    var removed: [TopicID] { lock.withLock { removals } }
    /// Links followed to add a favourite, in order.
    var added: [URL] { lock.withLock { additions } }
    /// Favourites added from a list (#869), with the page read for each, in order.
    var addedFromList: [ListAddition] { lock.withLock { listAdditions } }
    /// The row's last-page link handed with each addition from a list (#1504), in order.
    var addedFromListPaths: [String?] { lock.withLock { listAdditionPaths } }
    /// Links followed to mark a conversation unread, in order.
    var markedUnread: [URL] { lock.withLock { unreadLinks } }

    func removeFavorite(_ topic: TopicID) async throws(TopicFlagError) -> TopicFlagResult {
        lock.withLock { removals.append(topic) }
        return try await removeHandler(topic)
    }

    func addFavorite(link: URL) async throws(TopicFlagError) -> TopicFlagResult {
        lock.withLock { additions.append(link) }
        return try await addHandler(link)
    }

    func addFavorite(_ topic: TopicID, fromLastMessageOfPage page: Int, lastPagePath: String?) async throws(TopicFlagError)
        -> TopicFlagResult {
        lock.withLock {
            listAdditions.append(ListAddition(topic: topic, page: page))
            listAdditionPaths.append(lastPagePath)
        }
        return try await listAddHandler(topic, page)
    }

    func markUnread(link: URL) async throws(TopicFlagError) -> TopicFlagResult {
        lock.withLock { unreadLinks.append(link) }
        return try await unreadHandler(link)
    }
}

/// A favourite added from a list: the topic and the page read for it.
struct ListAddition: Equatable {
    var topic: TopicID
    var page: Int
}

/// HFR's confirmation of `action` on `topic`.
func confirmed(_ action: TopicFlagAction, _ topic: TopicID, _ message: String) -> TopicFlagResult {
    TopicFlagResult(action: action, topic: topic, message: message, refreshURL: URL(string: "https://forum.hardware.fr/")!)
}

/// A flagged row of category 13 (`flag: .blue`), on `pages` pages; `.unknown` read state as the favourites parser gives every
/// flags and favourites row (LOT-024), `.unread` for a forum row with the unread marker.
func flaggedTopic(_ number: Int, pages: Int = 1, flag: TopicFlag? = .blue, read: TopicReadState = .unknown) -> TopicSummary {
    TopicSummary(
        topicID: TopicID(category: .forum(13), topic: number), title: "Sujet \(number)", path: "/t13-\(number)",
        pageCount: pages, flag: flag, readState: read
    )
}
