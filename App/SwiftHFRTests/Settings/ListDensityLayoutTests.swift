import HFRModels
import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

/// Rows measured on real lists hosted in a window: « Mode compact » tightens the Favoris rows alone (#2053), the type scale every row
/// (LOT-169).
@MainActor
@Suite(.serialized)
struct ListDensityLayoutTests {
    private func topics() -> [TopicSummary] {
        (1...40).map { number in
            var topic = TopicSummary(
                topicID: TopicID(category: .forum(13), topic: number), title: "Sujet \(number)", path: "/t\(number)",
                starterOrInterlocutors: "membre", readState: number.isMultiple(of: 2) ? .unread : .read
            )
            topic.repliesCount = number
            return topic
        }
    }

    private func threads() -> [PrivateMessageThread] {
        (1...40).map { number in
            var summary = TopicSummary(
                topicID: TopicID(category: .privateMessages, topic: number), title: "Conversation \(number)", path: "/p\(number)",
                starterOrInterlocutors: "membre", readState: .read
            )
            summary.lastPost = LastPost(author: "autre", path: "/p\(number)#bas")
            return PrivateMessageThread(summary: summary, interlocutors: ["membre"], isGroup: false)
        }
    }

    /// Rows fully visible in a 402 × 874 pt window (an iPhone 18 Pro screen).
    private func visibleRows(_ list: some View, percent: Int) async -> Int {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene else {
            return -1
        }
        let host = UIHostingController(rootView: list.appTypography(TextScale(percent: percent), density: .regular))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        var count = 0
        // Polls until the list has laid out its rows (a cold simulator can take a while).
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            guard let collection = Self.collectionView(in: host.view) else { return false }
            count = collection.visibleCells.filter { collection.bounds.contains($0.frame) }.count
            return count > 0
        }
        return count
    }

    private static func collectionView(in view: UIView) -> UICollectionView? {
        if let collection = view as? UICollectionView { return collection }
        return view.subviews.lazy.compactMap { collectionView(in: $0) }.first
    }

    /// The height of the first row of `list` under « Mode compact » on or off.
    private func rowHeight(_ list: some View, compactMode: Bool) async throws -> CGFloat {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let host = UIHostingController(rootView: list.appTypography(.standard, density: ListDensity(compactMode: compactMode)))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        var height: CGFloat = 0
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            height = Self.collectionView(in: host.view)?.visibleCells.map(\.frame.height).max() ?? 0
            return height > 0
        }
        return height
    }

    /// Two points less a row in a compact list, the text unchanged (`Favorites.swift:195-217` @ 87fe0d1c).
    @Test func aCompactListsRowsAreTwoPointsShorter() async throws {
        func list(_ density: ListDensity) -> some View {
            List(topics()) { TopicRowView(topic: $0).densityRowInsets() }.listStyle(.plain).environment(\.listDensity, density)
        }
        let regular = try await rowHeight(list(.regular), compactMode: false)
        let compact = try await rowHeight(list(.compact), compactMode: false)
        #expect(regular > 46 && abs(regular - compact - 2) < 0.5, "regular \(regular), compact \(compact)")
    }

    /// A category's rows, the search results and the conversations do not follow « Mode compact ».
    @Test func theOtherListsIgnoreCompactMode() async throws {
        let topicRows = List(topics()) { TopicRowView(topic: $0).densityRowInsets() }.listStyle(.plain)
        let results = List(topics()) { SearchResultRow(topic: $0) {} }.listStyle(.plain)
        let conversations = List(threads(), id: \.summary.id) { MessageRowView(thread: $0, isUnread: false) }.listStyle(.plain)
        let off = [
            try await rowHeight(topicRows, compactMode: false), try await rowHeight(results, compactMode: false),
            try await rowHeight(conversations, compactMode: false)
        ]
        let compact = [
            try await rowHeight(topicRows, compactMode: true), try await rowHeight(results, compactMode: true),
            try await rowHeight(conversations, compactMode: true)
        ]
        #expect(off.allSatisfy { $0 > 0 } && compact == off, "off \(off), compact \(compact)")
    }

    @Test func seventyPercentShowsMoreRowsThanTheDefault() async {
        let list = List(topics()) { TopicRowView(topic: $0) }.listStyle(.plain)
        let standard = await visibleRows(list, percent: 100)
        let small = await visibleRows(list, percent: 70)
        #expect(standard > 0)
        #expect(small > standard, "100 % \(standard), 70 % \(small)")
    }
}
