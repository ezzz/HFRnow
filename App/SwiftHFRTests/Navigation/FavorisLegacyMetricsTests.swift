import HFRModels
import SwiftUI
@testable import SwiftHFR
import Testing

/// #1677 (operator, 2026-12-07): the Favoris list takes legacy's row, header and spacing metrics at the default settings
/// (`Favorites.swift:188-215, 383-388, 1121` and `Common.swift:3608-3650` @ 87fe0d1c), measured on the Mac on the same screen.
@MainActor
struct FavorisLegacyMetricsTests {
    private func topic(_ state: TopicReadState, flagPath: String? = "/flag") -> TopicSummary {
        TopicSummary(
            topicID: TopicID(category: .forum(13), topic: 1), title: "Sujet", path: "/t1",
            starterOrInterlocutors: "membre", flagPath: flagPath, readState: state
        )
    }

    @Test("Regular rows: 14.3 pt title and 13 pt info line at the default size, as legacy (`titleBaseSize`, footer 13)")
    func regularFonts() {
        let scale = TextScale.standard
        #expect(ListDensity.regular.titleBaseSize == 14.3)
        let title = scale.pointSize(base: ListDensity.regular.titleBaseSize, relativeTo: ListDensity.regular.titleSizeStyle, at: .large)
        #expect(abs(title - 14.3) < 0.001)
        #expect(scale.pointSize(ListDensity.regular.infoStyle, at: .large) == 13)
    }

    @Test("A sized text grows with Dynamic Type as its style does, and with the in-app percentage")
    func sizedTextScales() {
        let style = Font.TextStyle.subheadline
        let large = TextScale.standard.pointSize(base: 14.3, relativeTo: style, at: .large)
        let xxxLarge = TextScale.standard.pointSize(base: 14.3, relativeTo: style, at: .xxxLarge)
        let ratio = TextScale.standard.pointSize(style, at: .xxxLarge) / TextScale.standard.pointSize(style, at: .large)
        #expect(abs(xxxLarge - large * ratio) < 0.001)
        #expect(xxxLarge > large)
        #expect(abs(TextScale(percent: 130).pointSize(base: 14.3, relativeTo: style, at: .large) - 14.3 * 1.3) < 0.001)
        #expect(TextScale(percent: 70).pointSize(base: 14.3, relativeTo: style, at: .large) >= TextScale.minimumPointSize)
    }

    @Test("Compact rows keep their 13 pt title and 12 pt info line")
    func compactFonts() {
        #expect(ListDensity.compact.titleBaseSize == 13)
        #expect(TextScale.standard.pointSize(ListDensity.compact.infoStyle, at: .large) == 12)
    }

    @Test("Regular insets: 7.5 pt above and below, so a one-line row is about 52 pt high; sections are 12 pt apart (#1677)")
    func regularRowMetrics() {
        #expect(ListDensity.regular.rowInsets.top == 7.5)
        #expect(ListDensity.regular.rowInsets.bottom == 7.5)
        #expect(ListDensity.regular.lineSpacing == 4)
        #expect(ListDensity.regular.groupSpacing == 12)
        #expect(ListDensity.compact.groupSpacing == 6)
    }

    @Test("A section header takes legacy's paddings: -2 / -2 (regular), +1 / +1 when folded; compact -4 / -5 and -1 / -2")
    func headerPaddings() {
        #expect(ListDensity.regular.headerPadding(isCollapsed: false) == VerticalPadding(top: -2, bottom: -2))
        #expect(ListDensity.regular.headerPadding(isCollapsed: true) == VerticalPadding(top: 1, bottom: 1))
        #expect(ListDensity.compact.headerPadding(isCollapsed: false) == VerticalPadding(top: -4, bottom: -5))
        #expect(ListDensity.compact.headerPadding(isCollapsed: true) == VerticalPadding(top: -1, bottom: -2))
    }

    @Test("The fold chevron is an overlay with legacy's 38 × 28 pt hit area, not a 44 pt row of the header (#1677: 64 pt against 36)")
    func chevronDoesNotSizeTheHeader() {
        #expect(TopicListView.chevronHitSize == CGSize(width: 38, height: 28))
        #expect(TopicListView.headerTrailingRoom == 34)
    }

    @Test("Bold is « never visited », as legacy (`isVisited`, `Favorites.swift:1091-1094`): unread and unknown are bold, read is not")
    func boldIsNeverVisited() {
        #expect(LegacyTopicRowView.titleWeight(for: topic(.unread), markedRead: false) == .semibold)
        #expect(LegacyTopicRowView.titleWeight(for: topic(.unknown), markedRead: false) == .semibold)
        #expect(LegacyTopicRowView.titleWeight(for: topic(.read), markedRead: false) == .regular)
        #expect(LegacyTopicRowView.titleWeight(for: topic(.unread), markedRead: true) == .regular)
        #expect(LegacyTopicRowView.titleWeight(for: topic(.unknown), markedRead: true) == .regular)
        #expect(LegacyTopicRowView.titleWeight(for: topic(.unknown, flagPath: nil), markedRead: false) == .regular)
    }
}
