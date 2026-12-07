import HFRModels
import SwiftUI
import UIKit

// New in SwiftHFR (#842, operator decision of 2026-11-18, option B): a gallery theme recolours the native lists (rows, separators,
// selection, section headers, the large title) through these modifiers, the only place that rule lives; #836 later merges the list
// copies and their call sites, and the modifiers come along. Legacy applies none of them (pixel-identical, LOT-188).
/// The colours a native list draws under a gallery theme (THEMES.md §3): a row and its text on `surface`, the selected row on
/// `selection`, `separator`, and on `background` the screen of a sheet, the section headers and the large title. Each is
/// dynamic (light and dark).
struct ThemedListColors {
    /// The screen behind a list that no `appScreenBackground()` paints (a sheet on a plain stack): `background`.
    let screen: UIColor
    /// A row or card (`surface`, THEMES.md §3 "rows and cards").
    let row: UIColor
    /// The selected row (`selection`).
    let selectedRow: UIColor
    /// Row and section separators (`separator`, one definition, #572).
    let separator: UIColor
    /// A row's text (`textPrimary`): the primary style of the row, so `.primary` text (an unread MP title, #651) reads it.
    let text: UIColor
    /// A row's secondary text (`textSecondary`): the secondary style, so `.secondary` text (a read MP title, #651) reads it.
    let secondaryText: UIColor
    /// Section headers and footers, drawn on `background` (`sectionHeader`).
    let sectionHeader: UIColor
    /// The large title, drawn on `background` (`title`).
    let title: UIColor
    /// The web forum's table look (`listStyle: ogTable`, LOT-193), or nil for every other theme.
    var table: ThemedTableColors?
}

/// What `listStyle: ogTable` adds to a list (LOT-193): a section header drawn with `themedBandHeader()` is a band (`headerBand`,
/// text `onHeaderBand`), the rows alternate `surface` and `alternateCell`, and a row's info line and counters are `meta` and
/// `counter`, as the forum's tables do.
struct ThemedTableColors {
    /// The section header's band (`headerBand`).
    let headerBand: UIColor
    /// The text on the band (`onHeaderBand`).
    let onHeaderBand: UIColor
    /// Every other row (`alternateCell`).
    let alternateCell: UIColor
    /// The info line of a row (`meta`: last poster and date).
    let meta: UIColor
    /// The counters of a row (`counter`: the page count).
    let counter: UIColor
}

/// The colours resolved for the appearance last asked (#1501). Every row of a themed list reads them at each evaluation, and a
/// build is 8 to 13 `themeColor` calls (two `UIColor` and a provider each): one slot keyed by what they derive from
/// (`themeVariants`, `themeListStyle`) is enough, since the screen shows one theme at a time and the colours are dynamic (a
/// light/dark flip changes no key).
private final class ThemedListColorsCache: @unchecked Sendable {
    static let shared = ThemedListColorsCache()
    private struct Key: Equatable {
        var variants: ThemeDefinition.Variants?
        var listStyle: ThemeDefinition.ListStyle
    }

    private let lock = NSLock()
    private var slot: (key: Key, colors: ThemedListColors?)?
    private var builds = 0

    func colors(for appearance: ThemeAppearance) -> ThemedListColors? {
        let key = Key(variants: appearance.themeVariants, listStyle: appearance.themeListStyle)
        lock.lock()
        defer { lock.unlock() }
        if let slot, slot.key == key { return slot.colors }
        let colors = appearance.buildListColors()
        slot = (key, colors)
        builds += 1
        return colors
    }

    var buildCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return builds
    }
}

extension ThemeAppearance {
    /// The colours of a themed native list, or nil for Legacy: the system's, untouched (no modifier is applied at all). Built once
    /// per theme (#1501): two reads of one appearance, or of two equal ones, return the same colour objects.
    var listColors: ThemedListColors? {
        // Legacy has nothing to build: no lock, no key.
        guard themeVariants != nil else { return nil }
        return ThemedListColorsCache.shared.colors(for: self)
    }

    /// How many times `listColors` was built rather than read (#1501 test seam).
    static var listColorsBuildCount: Int { ThemedListColorsCache.shared.buildCount }

    fileprivate func buildListColors() -> ThemedListColors? {
        guard let screen = themeColor(\.background), let row = themeColor(\.surface), let selectedRow = themeColor(\.selection),
              let separator = themeColor(\.separator),
              let text = themeColor(\.textPrimary), let secondaryText = themeColor(\.textSecondary),
              let sectionHeader = themeColor(\.sectionHeader), let title = themeColor(\.title) else { return nil }
        var colors = ThemedListColors(
            screen: screen, row: row, selectedRow: selectedRow, separator: separator, text: text, secondaryText: secondaryText,
            sectionHeader: sectionHeader, title: title
        )
        if themeListStyle == .ogTable, let band = themeColor(\.resolvedHeaderBand), let onBand = themeColor(\.resolvedOnHeaderBand),
           let alternate = themeColor(\.resolvedAlternateCell), let meta = themeColor(\.resolvedMeta),
           let counter = themeColor(\.resolvedCounter) {
            colors.table = ThemedTableColors(
                headerBand: band, onHeaderBand: onBand, alternateCell: alternate, meta: meta, counter: counter
            )
        }
        return colors
    }
}

extension View {
    /// A native list row (or every row of a `Section`, `ForEach` or `Group` it wraps) under the theme (#842): background and
    /// separators. Its text is `themedRowText()`'s, applied where the row's content is drawn, so a `Button` row keeps its tint (the
    /// accent, `accentText`): a foreground style set on the row would replace it. The background follows the list look (#1107):
    /// `surface` in the classic look, none in the dense one (the rows on the theme's background), and `selection` for a selected
    /// row in both, since a row background replaces the system's own selection fill. A row's own `listRowBackground` set inside
    /// it wins (`listLookRows()`). `listLookRows()` and `listLookRow(isSelected:)` hand their rows to it under a theme. Legacy:
    /// nothing.
    /// `isAlternate` marks every other row of a list: only the table look (`listStyle: ogTable`) draws it, in `alternateCell`.
    /// `position` (a section's rows, `ThemedSection` or `ThemedRows`) lets a flat theme outline the group (#1456,
    /// `GroupOutline.swift`); a row with none draws no outline, so a list whose card is the list's own (the iPad sidebar) is never boxed.
    func themedListRow(isSelected: Bool = false, isAlternate: Bool = false, position: GroupRowPosition? = nil) -> some View {
        modifier(ThemedListRow(isSelected: isSelected, isAlternate: isAlternate, position: position))
    }

    /// A row's text under the theme (#842): `textPrimary` as the primary style and `textSecondary` as the secondary one, so
    /// `.primary` and `.secondary` text follow. For a row's own content (a topic, a conversation, a forum, a field), never
    /// around a `Button` whose label should keep the tint. Native text elsewhere keeps the system label of the appearance the
    /// theme shows in, which its contrast test checks on `surface`. Legacy: nothing.
    func themedRowText() -> some View { modifier(ThemedListText(role: .rowText)) }

    /// A list or form shown in a sheet on a plain `NavigationStack` (no `appScreenBackground()`): the theme's `background`
    /// behind it, under its themed headers and rows (#842). Legacy: nothing.
    func themedListScreen() -> some View { modifier(ThemedListScreen()) }

    /// A section header or footer under the theme (#842): its text in `sectionHeader`, which holds 4.5:1 on `background`.
    /// Legacy: nothing.
    func themedSectionHeader() -> some View { modifier(ThemedListText(role: .sectionHeader)) }

    /// A destructive `Button` that is a row of a themed list (#1121): under a theme its label takes the theme's error text
    /// (`ThemeAppearance.themeErrorText`, #1659; the system red measures 3.75:1 on some themes' `surface`). The system still
    /// dims it when disabled, explicit style included (CI render of #1350: errorText at about 0.5 over `surface`), so no opacity
    /// is added here. Never on a `.plain`
    /// button (the role's red does not reach its glyph), an alert, a dialog, a swipe action or a toolbar. Legacy: nothing.
    func themedDestructive() -> some View { modifier(ThemedDestructive()) }

    /// A section **header** (never a footer) of a list under the theme: `themedSectionHeader()`, and in the table look
    /// (`listStyle: ogTable`, classic look) the forum's band, `headerBand` behind its text in `onHeaderBand` (#734). The band is
    /// aligned with the card and its text inset; the dense look keeps the plain header. Legacy: nothing.
    func themedBandHeader() -> some View { modifier(ThemedBandHeader()) }

    /// The info line of a row (the last poster and date) in the table look's `meta` (classic rows only, #1659); unchanged
    /// otherwise (#734).
    func themedMeta() -> some View { modifier(ThemedTableText(role: .meta)) }

    /// The counters of a row (the page count) in the table look's `counter` (classic rows only, #1659); unchanged otherwise
    /// (#734).
    func themedCounter() -> some View { modifier(ThemedTableText(role: .counter)) }

    /// A screen's large title under the theme (#842): `title`, which holds 4.5:1 on `background`. Legacy: nothing.
    func themedTitle() -> some View { modifier(ThemedListText(role: .title)) }
}

struct ThemedListRow: ViewModifier {
    let isSelected: Bool
    var isAlternate = false
    var position: GroupRowPosition?
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.listLook) private var look

    /// Legacy keeps `content` as is; only a change between Legacy and a theme changes the structure, which the user asked for
    /// (as `appScreenBackground()`), never a flip of appearance (the colours are dynamic).
    @ViewBuilder func body(content: Content) -> some View {
        if let colors = appearance.listColors {
            let separator = Color(uiColor: colors.separator)
            content
                .listRowBackground(rowBackground(colors))
                .listRowSeparatorTint(separator)
                .listSectionSeparatorTint(separator)
        } else {
            content
        }
    }

    /// The row's fill, with the group outline (#1456) in the classic look, where a card exists to be outlined.
    @ViewBuilder private func rowBackground(_ colors: ThemedListColors) -> some View {
        let fill = Self.background(colors, isSelected: isSelected, isAlternate: isAlternate, look: look)
        if look == .classic, let position, let outline = appearance.groupOutlineColor {
            GroupOutlineRowBackground(fill: fill, outline: Color(uiColor: outline), position: position)
        } else {
            fill
        }
    }

    /// A themed row's background: `selection` when selected, else `surface` in the classic look (`alternateCell` on every other
    /// row of a table theme) and none in the dense one.
    static func background(_ colors: ThemedListColors, isSelected: Bool, isAlternate: Bool = false, look: ListLook) -> Color {
        if isSelected { return Color(uiColor: colors.selectedRow) }
        if isAlternate, look == .classic, let table = colors.table { return Color(uiColor: table.alternateCell) }
        return look == .dense ? DenseListLook.rowBackground : Color(uiColor: colors.row)
    }
}

private struct ThemedListText: ViewModifier {
    enum Role { case rowText, sectionHeader, title }
    let role: Role
    @Environment(\.themeAppearance) private var appearance

    @ViewBuilder func body(content: Content) -> some View {
        if let colors = appearance.listColors {
            let (primary, secondary) = Self.colors(role, colors)
            content.foregroundStyle(Color(uiColor: primary), Color(uiColor: secondary))
        } else {
            content
        }
    }

    /// The primary and secondary style of `role`. A header and the title use their token at both levels: a header's own
    /// `.secondary` text (a count) must stay on the token, not fade below its contrast.
    static func colors(_ role: Role, _ colors: ThemedListColors) -> (UIColor, UIColor) {
        switch role {
        case .rowText: (colors.text, colors.secondaryText)
        case .sectionHeader: (colors.sectionHeader, colors.sectionHeader)
        case .title: (colors.title, colors.title)
        }
    }
}

/// The header band of the table look (`themedBandHeader()`).
private struct ThemedBandHeader: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.listLook) private var look

    @ViewBuilder func body(content: Content) -> some View {
        if let table = appearance.listColors?.table, look == .classic {
            content
                .foregroundStyle(Color(uiColor: table.onHeaderBand))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: table.headerBand))
                // No extra inset: the band spans the card below it (the header's own inset is measured from the card's edge).
                .listRowInsets(EdgeInsets())
        } else {
            content.themedSectionHeader()
        }
    }
}

/// A row's `meta` or `counter` text in the table look's classic rows; the content as is for every other theme, Legacy and the
/// dense look, whose rows sit on the page, where only the row text tokens are checked (#1659: OG gris's `meta` and `counter`
/// hold on its rows, not on its mid-grey page).
private struct ThemedTableText: ViewModifier {
    enum Role { case meta, counter }
    let role: Role
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.listLook) private var look

    @ViewBuilder func body(content: Content) -> some View {
        if let table = appearance.listColors?.table, look == .classic {
            content.foregroundStyle(Color(uiColor: role == .meta ? table.meta : table.counter))
        } else {
            content
        }
    }
}

private struct ThemedDestructive: ViewModifier {
    @Environment(\.themeAppearance) private var appearance

    @ViewBuilder func body(content: Content) -> some View {
        if appearance.listColors != nil, let error = appearance.themeErrorText {
            content.foregroundStyle(Color(uiColor: error))
        } else {
            content
        }
    }
}

private struct ThemedListScreen: ViewModifier {
    @Environment(\.themeAppearance) private var appearance

    /// Values only, as `appScreenBackground()` (#1673): a change between Legacy and a theme (a season's included) keeps the sheet's
    /// state. Legacy's `.automatic` and empty background are what no modifier gives.
    func body(content: Content) -> some View {
        let colors = appearance.listColors
        content
            .scrollContentBackground(colors == nil ? .automatic : .hidden)
            .background {
                if let colors { Color(uiColor: colors.screen).ignoresSafeArea() }
            }
    }
}

/// The rows of one section under the theme, as `Group { … }.themedListRow()` did, each told its place in the section so that a flat
/// theme outlines the group as one shape (#1456, `GroupOutline.swift`). Put it directly in the `Section`, around every row.
struct ThemedRows<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        Group(subviews: content) { rows in
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                row.themedListRow(position: GroupRowPosition(index: index, count: rows.count))
            }
        }
    }
}

/// A list section whose rows, header and footer follow the theme (#842, #1540); Legacy draws what `Section` draws. The header is
/// the table look's band (`themedBandHeader()`), the footer the plain section text (`themedSectionHeader()`, never a band).
/// Every Réglages or form section goes through this, so a theme's band reaches all of them.
struct ThemedSection<Header: View, Footer: View, Content: View>: View {
    private let header: Header
    private let footer: Footer
    private let content: Content
    /// False for a section with no header: no empty band is drawn above it in the table look.
    private let hasHeader: Bool

    /// A header that is not plain text (a count, a custom view), a footer that may be empty (`EmptyView`, or a `Group` whose
    /// condition is false: the footer then draws nothing). The order is `Section(content:header:footer:)`'s, so a call reads
    /// `ThemedSection { rows } header: { … } footer: { … }`.
    init(
        @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer
    ) {
        self.header = header()
        self.footer = footer()
        self.content = content()
        hasHeader = true
    }

    @ViewBuilder var body: some View {
        if hasHeader {
            Section {
                ThemedRows { content }
            } header: {
                header.themedBandHeader()
            } footer: {
                footer.themedSectionHeader()
            }
        } else {
            Section {
                ThemedRows { content }
            } footer: {
                footer.themedSectionHeader()
            }
        }
    }
}

extension ThemedSection where Header == EmptyView {
    /// A section with a footer and no header (the first section of a form).
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        header = EmptyView()
        self.footer = footer()
        self.content = content()
        hasHeader = false
    }
}

extension ThemedSection where Footer == EmptyView {
    /// A header that is not plain text and no footer.
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

extension ThemedSection where Header == Text {
    /// A localized header, as `Section(_ titleKey:content:footer:)`.
    init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { Text(titleKey) }, footer: footer)
    }

    /// A header read verbatim, as `Section(_ title:content:footer:)` with a string value.
    init(verbatim title: some StringProtocol, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { Text(title) }, footer: footer)
    }
}

extension ThemedSection where Header == Text, Footer == EmptyView {
    /// A localized header and no footer, as `Section(_ titleKey:content:)`.
    init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(titleKey, content: content, footer: { EmptyView() })
    }

    /// A header read verbatim and no footer, as `Section(_ title:content:)` with a string value.
    init(verbatim title: some StringProtocol, @ViewBuilder content: () -> Content) {
        self.init(verbatim: title, content: content, footer: { EmptyView() })
    }
}

/// Error text on a list row (#842): the system red for Legacy, as before; under a theme its error text (`themeErrorText`: its
/// `errorText` token, else the app's `AccessibleColors.errorText`, #1659), which the theme's contrast test checks on its rows: the
/// system red is under 4.5:1 on some themes' rows.
struct ThemedErrorStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        guard environment.themeAppearance.listColors != nil, let error = environment.themeAppearance.themeErrorText else {
            return AnyShapeStyle(Color.red)
        }
        return AnyShapeStyle(Color(uiColor: error))
    }
}

/// Error text that is `AccessibleColors.errorText` under Legacy and the theme's error text under a theme (#1659): for a row
/// that already used the accessible red under Legacy (the « Plus » destructive entry, an expired account, the bookmarks' error
/// icon).
struct AccessibleErrorStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.themeAppearance.themeErrorText.map { AnyShapeStyle(Color(uiColor: $0)) } ?? AnyShapeStyle(AccessibleColors.errorText)
    }
}

extension ShapeStyle where Self == ThemedErrorStyle {
    /// `ThemedErrorStyle`: `.red` for Legacy, the accessible error colour under a theme.
    static var themedError: ThemedErrorStyle { ThemedErrorStyle() }
}

extension ShapeStyle where Self == AccessibleErrorStyle {
    /// `AccessibleErrorStyle`: the accessible error colour for Legacy, the theme's error text under a theme.
    static var accessibleError: AccessibleErrorStyle { AccessibleErrorStyle() }
}
