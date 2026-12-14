import SwiftUI

// New in SwiftHFR (#1107): the rows of a Réglages or form section carry the list look's row background. #1900 removed the gallery
// themes that also drew through these (#842: rows, headers, bands, outlines); what is left is the dense look's clear row
// (Réglages › Expérimental › « Lignes denses »), and with it gone a `ThemedSection` is a plain `Section`.
extension View {
    /// A native list row (or every row of a `Section`, `ForEach` or `Group` it wraps) in the list look (#1107): in a section's card
    /// (`position` given, `ThemedSection` or `ThemedRows`) the dense look's clear row, the system's card otherwise. A row with no
    /// `position` (the iPad sidebar, no card) keeps its content.
    func themedListRow(position: GroupRowPosition? = nil) -> some View {
        modifier(ThemedListRow(position: position))
    }
}

/// Where a row sits in its section: a `List` row cannot tell, so `ThemedSection` says.
enum GroupRowPosition: Equatable {
    case only, first, middle, last

    init(index: Int, count: Int) {
        switch (index == 0, index == count - 1) {
        case (true, true): self = .only
        case (true, false): self = .first
        case (false, true): self = .last
        case (false, false): self = .middle
        }
    }
}

struct ThemedListRow: ViewModifier {
    var position: GroupRowPosition?
    @Environment(\.listLook) private var look

    /// The structure depends on `position` alone, so a change of look only changes values.
    @ViewBuilder func body(content: Content) -> some View {
        if position != nil {
            content.listRowBackground(look == .dense ? DenseListLook.rowBackground : nil)
        } else {
            content
        }
    }
}

/// The rows of one section, each told its place in the section (`themedListRow(position:)`). Put it directly in the `Section`,
/// around every row.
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

/// A list section whose rows follow the list look (`ThemedRows`); its header and footer are `Section`'s.
struct ThemedSection<Header: View, Footer: View, Content: View>: View {
    private let header: Header
    private let footer: Footer
    private let content: Content
    /// False for a section with no header.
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
                header
            } footer: {
                footer
            }
        } else {
            Section {
                ThemedRows { content }
            } footer: {
                footer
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
