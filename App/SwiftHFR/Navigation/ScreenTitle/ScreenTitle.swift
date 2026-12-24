import SwiftUI

// New in SwiftHFR (#977, #978, #865, #1693; operator 2026-12-07): the main screens open with a large title and, once it has scrolled
// away, show a plain standard title in the bar (HIG: a large title « transitions to a standard title »): no glass, no tap. A pushed
// category list shows its name with legacy's « Page x / y » line under it. Legacy builds that two-line title in
// `MainWindow.swift` (`navigationSubtitleText` 412-418, the `.principal` item 819-834) @ 87fe0d1c; its `.caption2` sizes become the
// system's `.headline` title and a `.caption` line. Differences: the line also reads « y+ » while HFR's pager gives a lower bound
// (GAP-024, #980).
/// How a screen shows its title.
enum ScreenTitleStyle: Equatable, Sendable {
    /// A main screen: a large title as the first row of the content, and the plain title in the bar once that row has scrolled away.
    case largeThenInline
    /// A pushed screen (a category's topic list): the plain title in the bar from the start.
    case inline

    /// Whether the title is drawn in the bar, given whether the large title is still on screen.
    func showsBarTitle(headerVisible: Bool) -> Bool {
        switch self {
        case .inline: true
        case .largeThenInline: !headerVisible
        }
    }

    /// What the top bar's centre slot holds. The slot is never left empty (#1012). Hypothesis, to confirm on the device (#893): the
    /// `toolbar(removing: .title)` of the first version took the slot with it, so no title appeared at all.
    func presentation(headerVisible: Bool) -> BarTitlePresentation {
        showsBarTitle(headerVisible: headerVisible) ? .shown : .reserved
    }

    /// The title style of a topic list column: Favoris (the column with the favourites options) is a main screen, every other list
    /// is pushed from a forum row (#977, #978).
    static func topicList(isFavoritesRoot: Bool) -> ScreenTitleStyle {
        isFavoritesRoot ? .largeThenInline : .inline
    }
}

/// The state of the title in the bar's centre slot.
enum BarTitlePresentation: Equatable, Sendable {
    /// Drawn.
    case shown
    /// In the slot but invisible and hidden from VoiceOver: the large title is still on screen.
    case reserved
}

/// The second line of a paged list's title, as legacy (`navigationSubtitleText`, `MainWindow.swift:412-418` @ 87fe0d1c).
enum PageLine {
    /// « Page x / y », « y+ » while the last page is a lower bound (#980).
    static func text(page: Int, count: Int, isExact: Bool) -> String {
        PagerPageMenu(current: page, total: count, isExact: isExact).titleLine
    }
}

extension View {
    /// Gives the screen its title under the shared rule (#977, #978, #865, #1693). `visibility` tracks whether the `ScreenLargeTitle`
    /// row is on screen; an `.inline` screen has none and passes nil. `subtitle` is the line under the title of a paged list. The title
    /// stays the navigation title (back button, VoiceOver), but the system's own inline title is replaced by `BarTitle`, so no strip
    /// of the screen is kept for it and the content scrolls under the bar.
    func screenTitle(
        _ title: String, style: ScreenTitleStyle, subtitle: String? = nil, visibility: TitleVisibility? = nil
    ) -> some View {
        modifier(ScreenTitleModifier(title: title, subtitle: subtitle, style: style, visibility: visibility))
    }
}

private struct ScreenTitleModifier: ViewModifier {
    let title: String
    let subtitle: String?
    let style: ScreenTitleStyle
    let visibility: TitleVisibility?

    func body(content: Content) -> some View {
        content
            .modifier(LargeTitleScrollTracking(visibility: visibility))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    BarTitleSlot(title: title, subtitle: subtitle, style: style, visibility: visibility)
                }
                // A title is not a control: the bar must not put a glass capsule behind it.
                .sharedBackgroundVisibility(.hidden)
            }
    }
}

/// Whether a main screen's large title is on screen. A class of its own, read only by `BarTitleSlot`: if the list held this as `@State`
/// and read it in its `body`, every crossing of the large title would rebuild the whole list (#1015, suspect 1).
@MainActor @Observable
final class TitleVisibility {
    /// True at landing, while the large title is the first row on screen.
    var isHeaderVisible = true
    /// The large title's height, measured on iOS 26 only (`LargeTitleScrollTracking`); nil until it is laid out.
    var titleHeight: CGFloat?
    #if DEBUG
    /// Test seam (#1015): how many times the large title reported leaving or coming back.
    @ObservationIgnored private(set) var reports = 0
    #endif

    /// The large title's report: it is on screen or not.
    func report(_ visible: Bool) {
        isHeaderVisible = visible
        #if DEBUG
        reports += 1
        #endif
    }
}

/// Reports the large title leaving and coming back on iOS 26, from the scroll offset of the list (#1740). There,
/// `onScrollVisibilityChange` on a list row says nothing while the row scrolls away, only once it is back (measured on 26.5, by a drag and
/// by a programmatic scroll): the bar kept no title on a scrolled screen. iOS 27 keeps the row's own report (`LargeTitleReport`).
/// Only this modifier reads `titleHeight`, so its measure does not rebuild the list.
struct LargeTitleScrollTracking: ViewModifier {
    let visibility: TitleVisibility?
    /// From the top of the content to the top of the title in an inset-grouped list: the section's margin and the row's own
    /// (measured on 26.5: 35 + 15).
    nonisolated static let titleTop: CGFloat = 50

    /// Whether at least half of a title `height` tall is still below the bar once the content has moved up by `scrolled`.
    nonisolated static func showsTitle(scrolled: CGFloat, height: CGFloat?) -> Bool {
        guard let height else { return true }
        return scrolled < titleTop + height / 2
    }

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content
        } else if let visibility {
            let height = visibility.titleHeight
            content.onScrollGeometryChange(for: Bool.self) { geometry in
                Self.showsTitle(scrolled: geometry.contentOffset.y + geometry.contentInsets.top, height: height)
            } action: { _, shows in
                visibility.report(shows)
            }
        } else {
            content
        }
    }
}

/// What the large title's row tells `TitleVisibility`: that it is on screen or not (iOS 27), or its height (iOS 26, where
/// `LargeTitleScrollTracking` works out the rest).
private struct LargeTitleReport: ViewModifier {
    let visibility: TitleVisibility

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.onScrollVisibilityChange { visibility.report($0) }
        } else {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibility.titleHeight = $0 }
        }
    }
}

/// The bar's centre slot: the title, or its invisible placeholder (see `ScreenTitleStyle.presentation`). It is the only reader of
/// `TitleVisibility`, so a crossing redraws this view and nothing else.
private struct BarTitleSlot: View {
    let title: String
    let subtitle: String?
    let style: ScreenTitleStyle
    let visibility: TitleVisibility?

    var body: some View {
        // An `.inline` screen has no large title: nil reads as "gone".
        let presentation = style.presentation(headerVisible: visibility?.isHeaderVisible ?? false)
        BarTitle(title: title, subtitle: subtitle)
            .opacity(presentation == .shown ? 1 : 0)
            .accessibilityHidden(presentation == .reserved)
    }
}

/// The title in the bar: plain text in the system's title style, one line cut with « … », and under it the page line of a paged list.
/// Not a control by default: no glass, no gesture; VoiceOver reads a header. A reader gives it an `action` (#1831): the title is then
/// a plain-looking button (no capsule) that opens the page sheet, read as a header and a button with its hint.
struct BarTitle: View {
    let title: String
    var subtitle: String?
    /// The stack depth of a reader a followed link pushed (`ReaderStackDepthCapsule`, from 1); 0 draws no capsule.
    var depth = 0
    /// What a tap does; nil keeps the title a plain label (#1693: no title control without an action).
    var action: (@MainActor () -> Void)?
    /// VoiceOver's hint of `action`.
    var actionHint = ""

    /// VoiceOver traits of the title: a header, never a button (#1693).
    static let traits: AccessibilityTraits = .isHeader
    /// VoiceOver traits of a title that has an action (#1831): the header it is, and a button.
    static let actionTraits: AccessibilityTraits = [.isHeader, .isButton]

    var body: some View {
        if let action {
            Button(action: action) { label }
                .buttonStyle(.plain)
                .accessibilityAddTraits(Self.actionTraits)
                .accessibilityHint(actionHint)
        } else {
            label.allowsHitTesting(false).accessibilityAddTraits(Self.traits)
        }
    }

    private var label: some View {
        VStack(spacing: 2) {
            ReaderTitleWithDepth(depth: depth, title: title)
            if let subtitle {
                Text(subtitle)
                    .scaledFont(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        // Capped so two lines are less likely to outgrow the bar; unmeasured at XL and on the Duo cover (device check on #893).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The large title of a main screen: the first row of its list or form, which scrolls with the content. It reports whether it is
/// on screen, so the bar's title takes over once it is gone.
struct ScreenLargeTitle: View {
    let title: String
    let visibility: TitleVisibility

    var body: some View {
        // Its own section: in an inset-grouped list, a row outside any section shares the implicit one, and this clear row would
        // take the first real row's rounded top corners.
        Section {
            Text(title)
                .scaledFont(.largeTitle)
                .fontWeight(.bold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .modifier(LargeTitleReport(visibility: visibility))
                // #1107: a row trait set below `onScrollVisibilityChange` is not honoured (measured: the clear background,
                // hidden separator and 4 pt insets this row used to set there were ignored, so the title sits on the card,
                // 16 pt in). They are dropped: the title keeps the card's own background.
        }
    }
}
