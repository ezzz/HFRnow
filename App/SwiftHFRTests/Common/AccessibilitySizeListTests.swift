import HFRModels
import HFRStorage
import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

/// The frames SwiftUI drew hosted rows at, by row, in window coordinates.
@MainActor
private final class RowFrames { var frames: [Int: CGRect] = [:] }

/// #1439, round 1: in a list cell at Accessibilité XL, a stacked footer side that needs exactly two lines was given one and lost its
/// date (166 pt cell for a 205 pt row, posters of 7 to 18 characters), while one or three lines fitted; the row alone sized right.
/// Each check hosts one row per poster length, through the app's row chain (`themedRowText`, `listLookRow`, `rowPill`, the list's
/// `listLookRows` and `listLook`), and compares each row's height in the list with its height alone at the same width.
@MainActor
@Suite(.serialized)
struct AccessibilitySizeListTests {
    private static let size = DynamicTypeSize.accessibility3
    private static let lengths = Array(stride(from: 4, through: 26, by: 2))

    private func host(_ view: some View, height: CGFloat) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: height)
        window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(Self.size)
        window.rootViewController = UIHostingController(
            rootView: view.environment(\.dynamicTypeSize, Self.size).environment(ExperimentalSettings(store: InMemorySettingsStore()))
        )
        window.isHidden = false
        return window
    }

    /// Rows whose height in the list is less than alone at the same width, as « length: in list / alone ».
    private func cutRows<Row: View>(_ row: @escaping (Int) -> Row) async throws -> [String] {
        let box = RowFrames()
        let list = List {
            Section {
                ForEach(Self.lengths, id: \.self) { length in
                    row(length).themedRowText().listLookRow(isSelected: false).rowPill(nil)
                        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { box.frames[length] = $0 })
                }
            }
            .listLookRows()
        }
        .listLook()
        let window = try host(list, height: 6_000)
        for _ in 0..<100 where box.frames.count < Self.lengths.count {
            try await Task.sleep(for: .milliseconds(50))
            window.layoutIfNeeded()
        }
        window.isHidden = true
        try #require(box.frames.count == Self.lengths.count, "rows laid out: \(box.frames.keys.sorted())")
        var cut: [String] = []
        for length in Self.lengths {
            let frame = try #require(box.frames[length])
            let alone = try await HostedListRow.idealHeight(of: row(length).rowPill(nil), width: frame.width, at: Self.size)
            if frame.height < alone - 0.5 { cut.append("\(length): \(frame.height) / \(alone)") }
        }
        return cut
    }

    private static func poster(_ length: Int) -> String { String(repeating: "m", count: length) }

    /// Red without `LegacyTopicRowView`'s `fixedSize`: posters of 8 to 18 characters gave 166.7 pt rows for 205 pt alone.
    @Test(.timeLimit(.minutes(3)))
    func noTopicFooterIsCutInAListCell() async throws {
        let cut = try await cutRows { length in
            LegacyTopicRowView(topic: TopicSummary(
                topicID: TopicID(category: .forum(13), topic: length), title: "Les écrans UltraWide 21:9", path: "/t\(length)",
                pageCount: 452,
                lastPost: LastPost(author: Self.poster(length), path: "/t\(length)#bas", date: .now.addingTimeInterval(-79_200)),
                flagPath: "/t\(length)#t9", currentPage: 452, readState: .read
            ))
        }
        #expect(cut.isEmpty, "rows cut (poster length: height in the list / alone): \(cut)")
    }

    /// Guard: the Messages row's stacked footer (same `VStack`, no `fixedSize`) measured whole at every length; it stays so.
    @Test(.timeLimit(.minutes(3)))
    func noMessageFooterIsCutInAListCell() async throws {
        let cut = try await cutRows { length in
            var summary = TopicSummary(
                topicID: TopicID(category: .privateMessages, topic: length), title: "Sujet", path: "/p\(length)",
                starterOrInterlocutors: Self.poster(length), readState: .read
            )
            summary.lastPost = LastPost(author: Self.poster(length), path: "/p\(length)#bas", date: .now.addingTimeInterval(-600))
            return MessageRowView(thread: PrivateMessageThread(summary: summary, interlocutors: [Self.poster(length)]), isUnread: false)
        }
        #expect(cut.isEmpty, "rows cut (poster length: height in the list / alone): \(cut)")
    }
}
