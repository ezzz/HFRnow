import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (`toolbarStackIndicatorView`, `toolbarTitleView`) @ 87fe0d1c (`3476-3488`; `3410-3440`
// @ 2fe43da3, `602b900e`). Differences: the capsule is filled and labelled with the app's badge colours (4.5:1), not
// legacy's palette tint with white text; its sizes follow the app's type scale; the "back to root"
// button legacy dropped at `602b900e` is not ported (#682). Legacy's « x / y » line sits under it (`toolbarSubtitleView`,
// `MessagesView.swift:3461-3472, 3514-3521, 5553-5559` @ 87fe0d1c); the title is not tappable, the page choice is in « … » (#1954).
/// The title of a reader: a capsule with the stack depth when a followed link pushed it, the topic title, then the spinner's place.
struct ReaderTitleWithDepth: View {
    let depth: Int
    let title: String
    /// Legacy's small bold title (`caption2`, `MessagesView.swift:3496-3503`), of a reader and of a category list.
    var isSmall = false
    var spinner = TitleSpinner.none

    var body: some View {
        HStack(spacing: 4) {
            ReaderStackDepthCapsule(depth: depth)
            Text(title).scaledFont(isSmall ? .caption2 : .headline).bold(isSmall).lineLimit(1).truncationMode(.tail)
            if spinner != .none {
                // Hidden, it keeps its place: the title does not move when a load starts or ends (legacy's `opacity`).
                ProgressView()
                    .tint(Color.secondary)
                    .controlSize(.mini)
                    .frame(width: 12, height: 12)
                    .opacity(spinner == .spinning ? 1 : 0)
                    .accessibilityHidden(spinner != .spinning)
                    .accessibilityLabel("Chargement du contenu")
            }
        }
    }
}

/// The loading spinner beside a title (`toolbarTitleView`, `MessagesView.swift:3496-3512` @ 87fe0d1c, #2030).
enum TitleSpinner: Equatable {
    /// A title that has none: every screen but the reader.
    case none
    /// Its place is kept, nothing shows.
    case idle
    case spinning
}

/// The reader's principal toolbar item: the title (with the stack depth capsule of a pushed reader) and legacy's « x / y » line under
/// it. No glass capsule behind it (as `ScreenTitle`). Always present, as the depth is constant for a reader's life: the bar's items
/// never change identity.
struct ReaderTitleToolbar: ToolbarContent {
    let depth: Int
    let title: String
    /// The line under the title (`ReaderTitleLine`).
    let subtitle: String?
    let isLoading: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            BarTitle(title: title, subtitle: subtitle, isSmall: true, depth: depth, spinner: isLoading ? .spinning : .idle)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

/// The reader title's page line.
enum ReaderTitleLine {
    /// Legacy's « x / y » under the title (`toolbarSubtitleText`, `MessagesView.swift:3461-3472` @ 87fe0d1c), a single page
    /// included; nil before the first page. In the filter mode, « N posts | 3 à 5 » whatever the page on screen, as legacy
    /// (`favoritePostFilterResult.subtitle`, `:3462-3464`).
    static func subtitle(page: ReaderPage?, filtered: FilteredPostsResult? = nil) -> String? {
        if let filtered { return filtered.subtitle }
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
