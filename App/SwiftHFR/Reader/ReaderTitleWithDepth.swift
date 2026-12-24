import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (`toolbarStackIndicatorView`, `toolbarTitleView`) @ 87fe0d1c (`3476-3488`; `3410-3440`
// @ 2fe43da3, `602b900e`). Differences: the capsule is filled and labelled with the app's badge colours (4.5:1), not
// legacy's palette tint with white text; its sizes follow the app's type scale; the title keeps the system inline
// title's size (legacy sets it in caption2 bold); legacy's loading spinner stays in the reader's own state overlay; the "back to root"
// button legacy dropped at `602b900e` is not ported (#682). Legacy's « x / y » line sits under it (`toolbarSubtitleView`,
// `MessagesView.swift:3461-3472, 3514-3521, 5553-5559` @ 87fe0d1c); the title is not tappable, the page choice is in « … » (#1954).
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

/// The reader's principal toolbar item: the title (with the stack depth capsule of a pushed reader) and legacy's « x / y » line under
/// it. No glass capsule behind it (as `ScreenTitle`). Always present, as the depth is constant for a reader's life: the bar's items
/// never change identity.
struct ReaderTitleToolbar: ToolbarContent {
    let depth: Int
    let title: String
    let page: ReaderPage?

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            BarTitle(title: title, subtitle: ReaderTitleLine.subtitle(page: page), depth: depth)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

/// The reader title's page line.
enum ReaderTitleLine {
    /// Legacy's « x / y » under the title (`toolbarSubtitleText`, `MessagesView.swift:3461-3472` @ 87fe0d1c), a single page
    /// included; nil before the first page.
    static func subtitle(page: ReaderPage?) -> String? {
        guard let page else { return nil }
        return "\(page.currentPage) / \(max(page.maxPage, page.currentPage, 1))"
    }
}

/// The small capsule « ‹ N », shown from depth 1.
struct ReaderStackDepthCapsule: View {
    let depth: Int

    /// What VoiceOver says for `depth`; nil when no capsule shows (legacy `"\(navigationDepth) affichage de messages empilé"`).
    static func accessibilityLabel(depth: Int) -> String? {
        depth > 0 ? "\(depth) affichage de messages empilé" : nil
    }

    var body: some View {
        if let label = Self.accessibilityLabel(depth: depth) {
            let fill = AccessibleColors.color(.badgeFill)
            let onFill = AccessibleColors.color(.badgeText)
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
