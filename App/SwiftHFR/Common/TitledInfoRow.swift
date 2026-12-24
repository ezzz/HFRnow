import SwiftUI

/// What a row's info line says: `leading` on the left, `trailing` on the right (#1551).
struct RowInfo: Equatable {
    /// One side of the line.
    enum Side { case leading, trailing }

    /// The left side; nil draws none.
    var leading: String?
    /// What VoiceOver says for `leading`, when it is not the text itself.
    var leadingSpoken: String?
    /// The right side (« last poster - date »); nil draws none.
    var trailing: String?
    /// The side cut short when both do not fit on the line: the right one on the lists (« last poster - date »), the left one where
    /// the right is a short count (a search result's « N pages », #1716).
    var yields = Side.trailing
}

/// The one « title + two-sided info line » row of the lists (#1551, #836 family L3): topics, conversations, bookmarks, quality
/// alerts. It owns what they used to copy by hand: the title's text style and line limit from `ListDensity`, the info line's font
/// and colours, the stacking of the two sides at accessibility sizes (#1439, HIG: content laid out side by side is stacked). A
/// caller keeps what is its own: the marks around the title, the tint, the avatar, the date format, `listRowInsets` and the
/// accessibility value. `detail` sits between the title and the info line (legacy `TopicListRowView.detailContent`,
/// `Common.swift:3657-3665` @ 87fe0d1c: the excerpt of a search result, #1716).
struct TitledInfoRow<Lead: View, Badge: View, Detail: View>: View {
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
    @ViewBuilder let detail: Detail

    @Environment(\.listDensity) private var density
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The open topic's row (`SelectedTopicRow`): the title turns white, whatever its own colour.
    @Environment(\.isOnSelectedTopicRow) private var isOnSelectedTopicRow

    init(
        title: String, titleWeight: Font.Weight = .regular, titleStyle: AnyShapeStyle? = nil, titleTextStyle: Font.TextStyle? = nil,
        titleLines: Int? = nil, info: RowInfo, stacksLead: Bool = true,
        @ViewBuilder lead: () -> Lead, @ViewBuilder badge: () -> Badge, @ViewBuilder detail: () -> Detail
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
        self.detail = detail()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density.lineSpacing) {
            titleLine
            detail
            infoLine
        }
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
        let style = isOnSelectedTopicRow ? AnyShapeStyle(SelectedTopicRow.text) : titleStyle
        if let style { text.foregroundStyle(style) } else { text }
    }

    /// Legacy's footer: the left side and the right side, stacked at accessibility sizes (#1439: side by side, the right side lost
    /// its date to the ellipsis and « 452 / 452 » wrapped).
    @ViewBuilder private var infoLine: some View {
        if info.leading != nil || info.trailing != nil {
            twoSided.scaledFont(density.infoStyle).rowSecondaryStyle()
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
                if let leading = info.leading { leadingText(leading).lineLimit(1).layoutPriority(info.yields == .leading ? -1 : 0) }
                Spacer(minLength: 0)
                if let trailing = info.trailing { trailingText(trailing).lineLimit(1).layoutPriority(info.yields == .trailing ? -1 : 0) }
            }
        }
    }

    private func leadingText(_ text: String) -> some View {
        Text(text).accessibilityLabel(info.leadingSpoken ?? text)
    }

    private func trailingText(_ text: String) -> some View { Text(text) }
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

extension TitledInfoRow where Detail == EmptyView {
    /// A row with nothing between its title and its info line (every list row but a search result).
    init(
        title: String, titleWeight: Font.Weight = .regular, titleStyle: AnyShapeStyle? = nil, titleTextStyle: Font.TextStyle? = nil,
        titleLines: Int? = nil, info: RowInfo, stacksLead: Bool = true,
        @ViewBuilder lead: () -> Lead, @ViewBuilder badge: () -> Badge
    ) {
        self.init(
            title: title, titleWeight: titleWeight, titleStyle: titleStyle, titleTextStyle: titleTextStyle, titleLines: titleLines,
            info: info, stacksLead: stacksLead, lead: lead, badge: badge, detail: { EmptyView() }
        )
    }
}

extension TitledInfoRow where Lead == EmptyView, Badge == EmptyView, Detail == EmptyView {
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

extension TitledInfoRow where Badge == EmptyView, Detail == EmptyView {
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
