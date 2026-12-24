import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

@MainActor
private final class InfoRowSizeBox { var size: CGSize = .zero }

/// #1551: `TitledInfoRow` laid out for real: the whole title at every size (#2053), and the stacking of the two sides at an accessibility
/// size (#1439). Each check compares two rows that differ only by the setting under test.
@MainActor
@Suite(.serialized)
struct TitledInfoRowHostedTests {
    private static let width: CGFloat = 402
    private static let title = "Un sujet"
    private static let info = RowInfo(leading: "⚑ 12 / 12", trailing: "un posteur au pseudo assez long - 3 min")

    private func height(
        size: DynamicTypeSize = .large, info: RowInfo = Self.info
    ) async throws -> CGFloat {
        try await height(of: TitledInfoRow(title: Self.title, info: info), size: size)
    }

    /// The height of `row` laid out 402 pt wide.
    private func height(of row: some View, size: DynamicTypeSize = .large) async throws -> CGFloat {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let box = InfoRowSizeBox()
        let view = row
            .frame(width: Self.width, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGSize.self, of: \.size) { box.size = $0 }
            .environment(\.dynamicTypeSize, size)
            .frame(maxHeight: .infinity, alignment: .top)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: Self.width, height: 4_000)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            return box.size != .zero
        }
        return box.size.height
    }

    /// A title far longer than three lines is drawn whole at every text size (`Common.swift:3625-3627` @ 87fe0d1c, #2053): the row is as
    /// tall as the same title laid out alone in the width the count leaves it, plus the info line; the count keeps its one line.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility3, .accessibility5])
    func aLongTitleIsShownWholeBesideItsCount(size: DynamicTypeSize) async throws {
        let long = Array(repeating: "Un titre de sujet vraiment très long", count: 8).joined(separator: " ")
        func row(_ title: String) -> some View {
            TitledInfoRow(
                title: title, info: Self.info, lead: { EmptyView() }, badge: { UnreadPagesCapsule(text: "237", isVisited: false) }
            )
        }
        func text(_ title: String) -> some View {
            Text(title).scaledFont(base: ListRowMetrics.titleBaseSize, relativeTo: ListRowMetrics.titleSizeStyle)
        }
        let longRow = try await height(of: row(long), size: size), shortRow = try await height(of: row(Self.title), size: size)
        let longText = try await height(of: text(long), size: size), shortText = try await height(of: text(Self.title), size: size)
        let added = longRow - shortRow, needed = longText - shortText
        let line = try await height(of: text("Un"), size: size)
        #expect(needed > line * 2, "the case needs more than three lines: \(needed) / \(line)")
        // Half a line of tolerance: the capsule may be a little taller than a one-line title.
        #expect(added >= needed - line / 2, "the title is cut: \(added) pt added, the whole title needs \(needed)")
    }

    /// At an accessibility size the two sides are stacked: the row with both sides is taller than the one with the left side
    /// alone by a whole line, where side by side the right side would share the left one's line.
    @Test func theTwoSidesStackAtAnAccessibilitySize() async throws {
        let both = RowInfo(leading: "⚑ 12 / 12", trailing: "poster - 3 min")
        let leftOnly = RowInfo(leading: "⚑ 12 / 12")
        let sideBothHeight = try await height(info: both)
        let sideLeftHeight = try await height(info: leftOnly)
        let stackedBoth = try await height(size: .accessibility3, info: both)
        let stackedLeft = try await height(size: .accessibility3, info: leftOnly)
        #expect(abs(sideBothHeight - sideLeftHeight) < 1, "side by side the right side adds no line: \(sideBothHeight) / \(sideLeftHeight)")
        #expect(stackedBoth > stackedLeft + 10, "stacked the right side adds a line: \(stackedBoth) / \(stackedLeft)")
    }

    /// A row with no info line is just the title: the info line adds its own height.
    @Test func theInfoLineAddsItsOwnHeight() async throws {
        let withInfo = try await height()
        let without = try await height(info: RowInfo())
        #expect(withInfo > without, "with \(withInfo), without \(without)")
    }

    // MARK: The callers

    /// A bookmark row stacks its two sides at an accessibility size.
    @Test func aBookmarkRowStacks() async throws {
        let row = BookmarkRow(bookmark: sampleBookmark())
        let large = try await height(of: row)
        let stacked = try await height(of: row, size: .accessibility3)
        #expect(large > 0 && stacked > large * 2, "large \(large), accessibility3 \(stacked)")
    }
}
