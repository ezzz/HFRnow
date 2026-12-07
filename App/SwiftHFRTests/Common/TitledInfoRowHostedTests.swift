import HFRStorage
import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

@MainActor
private final class InfoRowSizeBox { var size: CGSize = .zero }

/// #1551: `TitledInfoRow` laid out for real: the density's compact and regular heights, and the stacking of the two sides at an
/// accessibility size (#1439). Each check compares two rows that differ only by the setting under test.
@MainActor
@Suite(.serialized)
struct TitledInfoRowHostedTests {
    private static let width: CGFloat = 402
    private static let title = "Un sujet"
    private static let info = RowInfo(leading: "⚑ 12 / 12", trailing: "un posteur au pseudo assez long - 3 min")

    private func height(
        density: ListDensity = .regular, size: DynamicTypeSize = .large, info: RowInfo = Self.info
    ) async throws -> CGFloat {
        try await height(of: TitledInfoRow(title: Self.title, info: info), density: density, size: size)
    }

    /// The height of `row` laid out 402 pt wide.
    private func height(of row: some View, density: ListDensity = .regular, size: DynamicTypeSize = .large) async throws -> CGFloat {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let box = InfoRowSizeBox()
        let view = row
            .frame(width: Self.width, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGSize.self, of: \.size) { box.size = $0 }
            .environment(\.listDensity, density)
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

    /// Compact rows take the footnote title, the caption line and no line spacing: shorter than regular ones.
    @Test func aCompactRowIsShorterThanARegularOne() async throws {
        let regular = try await height(density: .regular)
        let compact = try await height(density: .compact)
        #expect(regular > 0 && compact > 0 && compact < regular, "regular \(regular), compact \(compact)")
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

    // MARK: The callers that did not follow the density before

    /// A bookmark row follows « Mode compact » and stacks its two sides at an accessibility size (the row had neither).
    @Test func aBookmarkRowFollowsTheDensityAndStacks() async throws {
        let row = BookmarkRow(bookmark: sampleBookmark())
        let regular = try await height(of: row, density: .regular)
        let compact = try await height(of: row, density: .compact)
        #expect(compact > 0 && compact < regular, "regular \(regular), compact \(compact)")
        let large = try await height(of: row)
        let stacked = try await height(of: row, size: .accessibility3)
        #expect(stacked > large * 2, "large \(large), accessibility3 \(stacked)")
    }

    /// An alert row follows « Mode compact » too.
    @Test func anAlertRowFollowsTheDensity() async throws {
        let model = QualityAlertsTestSupport.model(
            source: FakeQualityAlertsSource(items: try QualityAlertsTestSupport.capturedItems()), store: InMemorySettingsStore()
        )
        await model.load()
        let alert = try #require(model.rows.first)
        let regular = try await height(of: QualityAlertRow(row: alert, now: .now) {}, density: .regular)
        let compact = try await height(of: QualityAlertRow(row: alert, now: .now) {}, density: .compact)
        #expect(compact > 0 && compact < regular, "regular \(regular), compact \(compact)")
    }
}
