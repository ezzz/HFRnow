import SwiftUI

/// What a row's info line says: `leading` on the left, `trailing` on the right (#1551).
struct RowInfo: Equatable {
    /// The theme colour of the left side: the table look's `counter` (a page count) or its `meta` (a name).
    enum LeadingRole { case counter, meta }

    /// The left side; nil draws none.
    var leading: String?
    /// What VoiceOver says for `leading`, when it is not the text itself.
    var leadingSpoken: String?
    var leadingRole = LeadingRole.meta
    /// The right side (« last poster - date »); nil draws none.
    var trailing: String?
    /// EXPERIMENTAL(denseRows, #905): when set, one dense line replaces the two sides: `dense` is its text, nil draws no line.
    var isDense = false
    var dense: String?
}

/// The one « title + two-sided info line » row of the lists (#1551, #836 family L3): topics, conversations, bookmarks, quality
/// alerts. It owns what they used to copy by hand: the title's text style and line limit from `ListDensity`, the info line's font
/// and `themedMeta` / `themedCounter` colours, the stacking of the two sides at accessibility sizes (#1439, HIG: content laid out
/// side by side is stacked), and the row's text under a gallery theme (`themedRowText()`). A caller keeps what is its own: the
/// marks around the title, the tint, the avatar, the date format, `listRowInsets` and the accessibility value.
struct TitledInfoRow<Lead: View, Badge: View>: View {
    let title: String
    var titleWeight = Font.Weight.regular
    /// The title's colour; nil inherits the row's.
    var titleStyle: AnyShapeStyle?
    /// The title's text style; nil is the density's title size (`ListDensity.titleBaseSize`, legacy's 14.3 pt, #1677).
    var titleTextStyle: Font.TextStyle?
    /// Most title lines outside accessibility sizes; nil is `ListDensity.titleLineLimit`. The legacy topic row passes 2 (a fixed
    /// two lines the density never had; operator decision pending on #1551).
    var titleLines: Int?
    let info: RowInfo
    /// Whether `lead` sits on a line above the title at accessibility sizes (a capsule that alone takes a third of the width) or
    /// stays before it (a pin or a lock).
    var stacksLead = true
    @ViewBuilder let lead: Lead
    @ViewBuilder let badge: Badge

    @Environment(\.listDensity) private var density
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        title: String, titleWeight: Font.Weight = .regular, titleStyle: AnyShapeStyle? = nil, titleTextStyle: Font.TextStyle? = nil,
        titleLines: Int? = nil, info: RowInfo, stacksLead: Bool = true,
        @ViewBuilder lead: () -> Lead, @ViewBuilder badge: () -> Badge
    ) {
        self.title = title
        self.titleWeight = titleWeight
        self.titleStyle = titleStyle
        self.titleTextStyle = titleTextStyle
        self.titleLines = titleLines
        self.info = info
        self.stacksLead = stacksLead
        self.lead = lead()
        self.badge = badge()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density.lineSpacing) {
            titleLine
            infoLine
        }
        .themedRowText()
    }

    private var isAccessibilitySize: Bool { dynamicTypeSize.isAccessibilitySize }

    /// The lead, the title and the badge on one line; at accessibility sizes a stacking lead sits above the title.
    private var titleLine: some View {
        let stacked = stacksLead && isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: density.lineSpacing))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return layout {
            lead
            titleText
            if !stacked { Spacer(minLength: 0) }
            badge
        }
    }

    @ViewBuilder private var titleText: some View {
        let text = Text(title)
            .modifier(RowTitleFont(style: titleTextStyle))
            .fontWeight(titleWeight)
            .lineLimit(isAccessibilitySize ? nil : (titleLines ?? density.titleLineLimit))
        if let titleStyle { text.foregroundStyle(titleStyle) } else { text }
    }

    /// Legacy's footer: the left side and the right side, stacked at accessibility sizes (#1439: side by side, the right side lost
    /// its date to the ellipsis and « 452 / 452 » wrapped).
    @ViewBuilder private var infoLine: some View {
        if info.isDense {
            // EXPERIMENTAL(denseRows, #905, #973): one dense line replaces the two sides.
            if let dense = info.dense {
                Text(dense).scaledFont(.caption).foregroundStyle(.secondary).denseInfoLine(isAccessibilitySize: isAccessibilitySize)
            }
        } else if info.leading != nil || info.trailing != nil {
            twoSided.scaledFont(density.infoStyle).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var twoSided: some View {
        if isAccessibilitySize {
            VStack(alignment: .leading, spacing: density.lineSpacing) {
                if let leading = info.leading { leadingText(leading) }
                if let trailing = info.trailing { trailingText(trailing) }
            }
            // At its ideal height (#1439): in a list cell, a side that needs exactly two lines was given one and lost the date
            // (measured with a bare inset-grouped list as with the app's row chain); the row states its height.
            .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(spacing: 6) {
                if let leading = info.leading { leadingText(leading).lineLimit(1) }
                Spacer(minLength: 0)
                if let trailing = info.trailing { trailingText(trailing).lineLimit(1).layoutPriority(-1) }
            }
        }
    }

    @ViewBuilder private func leadingText(_ text: String) -> some View {
        switch info.leadingRole {
        case .counter: Text(text).themedCounter().accessibilityLabel(info.leadingSpoken ?? text)
        case .meta: Text(text).themedMeta().accessibilityLabel(info.leadingSpoken ?? text)
        }
    }

    private func trailingText(_ text: String) -> some View { Text(text).themedMeta() }
}

/// A row title's font: `style` when a caller gives one, else the density's (#1677).
private struct RowTitleFont: ViewModifier {
    let style: Font.TextStyle?
    @Environment(\.listDensity) private var density

    @ViewBuilder func body(content: Content) -> some View {
        if let style {
            content.scaledFont(style)
        } else {
            content.scaledFont(base: density.titleBaseSize, relativeTo: density.titleSizeStyle)
        }
    }
}

extension TitledInfoRow where Lead == EmptyView, Badge == EmptyView {
    /// A row with no mark before the title and no badge after it (a bookmark, a quality alert).
    init(
        title: String, titleWeight: Font.Weight = .regular, titleStyle: AnyShapeStyle? = nil, titleTextStyle: Font.TextStyle? = nil,
        info: RowInfo
    ) {
        self.init(
            title: title, titleWeight: titleWeight, titleStyle: titleStyle, titleTextStyle: titleTextStyle, info: info,
            lead: { EmptyView() }, badge: { EmptyView() }
        )
    }
}

extension TitledInfoRow where Badge == EmptyView {
    /// A row with a mark before the title and no badge (a conversation's « non lu » capsule).
    init(
        title: String, titleWeight: Font.Weight = .regular, titleStyle: AnyShapeStyle? = nil, info: RowInfo,
        @ViewBuilder lead: () -> Lead
    ) {
        self.init(
            title: title, titleWeight: titleWeight, titleStyle: titleStyle, info: info, lead: lead, badge: { EmptyView() }
        )
    }
}
