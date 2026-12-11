import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (`toolbarStackIndicatorView`, `toolbarTitleView`) @ 87fe0d1c (`3476-3488`; `3410-3440`
// @ 2fe43da3, `602b900e`). Differences: the capsule is filled and labelled with the app's badge colours (4.5:1, a theme's `unread` /
// `onUnread`), not legacy's palette tint with white text; its sizes follow the app's type scale; the title keeps the system inline
// title's size (legacy sets it in caption2 bold); legacy's loading spinner stays in the reader's own state overlay; the "back to root"
// button legacy dropped at `602b900e` is not ported (#682). #1831 adds the « Page x / y » line under it (`MessagesView.swift:5483-5488`
// @ 87fe0d1c; same look as the lists, GAP row through the PR's ledger) and a tap that opens the page sheet (operator, 2026-12-09).
/// The title of a reader a followed link pushed: a capsule with the stack depth, then the topic title.
struct ReaderTitleWithDepth: View {
    let depth: Int
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            ReaderStackDepthCapsule(depth: depth)
            Text(title).scaledFont(.headline).lineLimit(1).truncationMode(.tail)
        }
    }
}

/// The reader's principal toolbar item (#1831): the title (with the stack depth capsule of a pushed reader), the « Page x / y »
/// line under it on a topic of several pages, and a tap that opens the page sheet. No glass capsule behind it (as `ScreenTitle`).
/// Always present, as the depth is constant for a reader's life: the bar's items never change identity.
struct ReaderTitleToolbar: ToolbarContent {
    let depth: Int
    let title: String
    let page: ReaderPage?
    /// Whether the page sheet can be opened now: no composer open over the page (#653), no page loading (as « … › Page… »).
    let canChoosePage: Bool
    let askPage: @MainActor () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            BarTitle(
                title: title, subtitle: ReaderTitleLine.subtitle(page: page), depth: depth,
                action: ReaderTitleLine.offersPageChoice(page: page, allowed: canChoosePage) ? askPage : nil,
                actionHint: "Choisir une page"
            )
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

/// The reader title's page rules.
enum ReaderTitleLine {
    /// « Page x / y » under the title as legacy (`MessagesView.swift:5483-5488` @ 87fe0d1c), on a topic of several pages only, as the
    /// lists' line (`TopicListView.isPagerShown`); nil before the first page and on a single page.
    static func subtitle(page: ReaderPage?) -> String? {
        guard let page, page.maxPage > 1 else { return nil }
        return PageLine.text(page: page.currentPage, count: page.maxPage, isExact: true)
    }

    /// A tap on the title opens the page sheet (operator, 2026-12-09, #1831) when there is a page to choose, as « … › Page… ».
    static func offersPageChoice(page: ReaderPage?, allowed: Bool) -> Bool {
        allowed && (page.map { $0.maxPage > 1 } ?? false)
    }
}

/// The small capsule « ‹ N », shown from depth 1.
struct ReaderStackDepthCapsule: View {
    let depth: Int
    @Environment(\.themeAppearance) private var appearance

    /// What VoiceOver says for `depth`; nil when no capsule shows (legacy `"\(navigationDepth) affichage de messages empilé"`).
    static func accessibilityLabel(depth: Int) -> String? {
        depth > 0 ? "\(depth) affichage de messages empilé" : nil
    }

    var body: some View {
        if let label = Self.accessibilityLabel(depth: depth) {
            let fill = appearance.themeColor(\.unread).map { Color(uiColor: $0) } ?? AccessibleColors.color(.badgeFill)
            let onFill = appearance.themeColor(\.onUnread).map { Color(uiColor: $0) } ?? AccessibleColors.color(.badgeText)
            HStack(spacing: 2) {
                Image(systemName: "chevron.backward").imageScale(.small).fontWeight(.bold)
                Text("\(depth)").fontWeight(.bold).monospacedDigit()
            }
            .scaledFont(.caption2)
            .foregroundStyle(onFill)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(fill, in: Capsule())
            .accessibilityLabel(label)
        }
    }
}
