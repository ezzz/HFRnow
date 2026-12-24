import SwiftUI

// Port of HFRswift/Swift/Favorites.swift (FavoritesListDensity, `:188-217`) and AppSettingsView.swift (`:597`, with Common.swift
// compactListSectionSpacing, `:327-336`) @ 87fe0d1c. No difference: « Mode compact » tightens the Favoris rows, headers and sections and
// the sections of Réglages; every other list, and every text size (`ListRowMetrics`), stays as it is (#2053).
/// The density « Mode compact » (`compact_mode`) chooses for Favoris and Réglages; the other lists are always regular.
enum ListDensity: Sendable {
    case regular
    case compact

    /// The density of the "Mode compact" setting.
    init(compactMode: Bool) {
        self = compactMode ? .compact : .regular
    }

    /// Row insets: legacy's favourites row, from the cell edge to the text. Sides: list inset 12 + content padding 6
    /// (`Favorites.swift:201-214, 1135` @ 87fe0d1c; measured 19.3 pt to the title). Vertical: 7.5 gives the measured 52 pt one-line
    /// row and 11 pt to the title's cap top (#1677: legacy's 4 + 2 plus what its row adds around the text); compact takes legacy's 3
    /// instead of 4, one point less on each side.
    var rowInsets: EdgeInsets {
        switch self {
        case .regular: EdgeInsets(top: 7.5, leading: 18, bottom: 7.5, trailing: 18)
        case .compact: EdgeInsets(top: 6.5, leading: 18, bottom: 6.5, trailing: 18)
        }
    }

    /// Space between the sections of a topic list (legacy `sectionSpacing`: 12, compact 6; #1677).
    var groupSpacing: CGFloat {
        switch self {
        case .regular: 12
        case .compact: 6
        }
    }

    /// `groupSpacing` as the list's section spacing: set on the topic lists only, so Réglages keeps its own.
    var topicSectionSpacing: ListSectionSpacing { .custom(groupSpacing) }

    /// Space between the sections of Réglages, in points: 8 compact, 14 regular (`AppSettingsView.swift:597` @ 87fe0d1c:
    /// `compactListSectionSpacing(…, spacing: 8, regularSpacing: 14)`, `Common.swift:327-336`; #1849).
    var settingsSectionSpacing: CGFloat {
        switch self {
        case .compact: 8
        case .regular: 14
        }
    }

    /// A section header's extra padding above and below its text (legacy `sectionHeaderTopPadding` / `…BottomPadding`, and the
    /// `collapsed…` pair of a folded section): negative, it takes back part of the system's.
    func headerPadding(isCollapsed: Bool) -> VerticalPadding {
        switch (self, isCollapsed) {
        case (.regular, false): VerticalPadding(top: -2, bottom: -2)
        case (.regular, true): VerticalPadding(top: 1, bottom: 1)
        case (.compact, false): VerticalPadding(top: -4, bottom: -5)
        case (.compact, true): VerticalPadding(top: -1, bottom: -2)
        }
    }
}

/// Extra padding above and below a section header's text; negative values take back part of the system's.
struct VerticalPadding: Equatable, Sendable {
    var top: CGFloat
    var bottom: CGFloat
}

extension EnvironmentValues {
    /// The density « Mode compact » asks for on the Favoris lists; the app root sets it, `TopicListView` alone reads it.
    @Entry var favoritesDensity = ListDensity.regular
    /// The density of the list a row is in: regular everywhere but on a compact Favoris list (`TopicListView`).
    @Entry var listDensity = ListDensity.regular
}

/// Sets `ListDensity.rowInsets` on a row.
private struct DensityRowInsets: ViewModifier {
    @Environment(\.listDensity) private var density

    func body(content: Content) -> some View { content.listRowInsets(density.rowInsets) }
}

extension View {
    /// Sets the density's row insets on a row, outside any `.equatable()` wrapper (#1677: `listRowInsets` set inside the equatable
    /// row never reached the list, so the system's 20 pt side and 15 pt vertical insets drew, whatever the density).
    func densityRowInsets() -> some View { modifier(DensityRowInsets()) }

    /// The system's inner margin, whatever « Mode compact » says (#2053). Only for the profile and the side bar, which #2056 rewrites: to
    /// remove with their last call.
    func densityRowMargin() -> some View { self }

    /// As `densityRowMargin()`, for a section header.
    func densityHeaderMargin() -> some View { self }

    /// Applies the type scale and « Mode compact » to every screen below (LOT-169): the default font, the row height of every list,
    /// and the environment values the Favoris lists, the rows and the reader read.
    func appTypography(_ scale: TextScale, density: ListDensity) -> some View {
        scaledFont(.body)
            .environment(\.defaultMinListRowHeight, 44)
            .environment(\.favoritesDensity, density)
            .environment(\.textScale, scale)
    }
}
