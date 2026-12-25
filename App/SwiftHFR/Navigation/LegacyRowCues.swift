import SwiftUI

// Port of HFRswift/Swift/Common.swift (stickyAccentColor :894-899, unreadBadgeTextColor :906-908, unreadBadgeBackgroundColor :910-915,
// pin Image :3611-3616, unread capsule Text :3629-3638) @ 87fe0d1c (#1848). Differences: none; the open topic's row has them in white
// (`:3371-3384`, `SelectedTopicRow`, #2036).
/// Legacy's own pin and unread-pages capsule, drawn even where less readable than the #646 contrast colours.
enum LegacyRowCues {
    /// A colour in 0...1 sRGB components, as legacy writes them.
    struct Components: Equatable {
        let red: Double
        let green: Double
        let blue: Double
    }

    /// The capsule's fill: white or the secondary label, at an opacity.
    enum Fill: Equatable {
        case whiteAt(Double)
        case secondaryAt(Double)

        var color: Color {
            switch self {
            case .whiteAt(let opacity): .white.opacity(opacity)
            case .secondaryAt(let opacity): .secondary.opacity(opacity)
            }
        }
    }

    /// `stickyAccentColor`.
    static func pin(dark: Bool) -> Components {
        dark ? Components(red: 0.95, green: 0.49, blue: 0.25) : Components(red: 0.91, green: 0.30, blue: 0.24)
    }

    static func pinColor(dark: Bool) -> Color {
        let value = pin(dark: dark)
        return Color(red: value.red, green: value.green, blue: value.blue)
    }

    /// `unreadBadgeTextColor`: black in dark, white in light.
    static func capsuleTextIsBlack(dark: Bool) -> Bool { dark }

    /// `unreadBadgeBackgroundColor`: white at 0.78 (0.55 visited) in dark; the secondary label (at 0.5 visited) in light.
    static func capsuleFill(dark: Bool, isVisited: Bool) -> Fill {
        dark ? .whiteAt(isVisited ? 0.55 : 0.78) : .secondaryAt(isVisited ? 0.5 : 1)
    }

    static let capsuleHorizontalPadding: CGFloat = 4
    static let capsuleVerticalPadding: CGFloat = 2
    static let capsuleMinimumWidth: CGFloat = 20
}

/// The unread-pages capsule of a topic row, legacy's own.
struct UnreadPagesCapsule: View {
    let text: String
    /// Legacy's `isVisited`: the row is not drawn bold.
    let isVisited: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isOnSelectedTopicRow) private var isOnSelectedTopicRow

    var body: some View {
        let dark = colorScheme == .dark
        let fill = isOnSelectedTopicRow ? SelectedTopicRow.capsuleFill : LegacyRowCues.capsuleFill(dark: dark, isVisited: isVisited).color
        let number = LegacyRowCues.capsuleTextIsBlack(dark: dark) ? Color.black : Color.white
        Text(text)
            .scaledFont(.caption2)
            .bold()
            .padding(.horizontal, LegacyRowCues.capsuleHorizontalPadding)
            .padding(.vertical, LegacyRowCues.capsuleVerticalPadding)
            .frame(minWidth: LegacyRowCues.capsuleMinimumWidth)
            .background(Capsule().fill(fill))
            .foregroundStyle(isOnSelectedTopicRow ? SelectedTopicRow.text : number)
    }
}

extension View {
    /// The pin's and lock's font, `.caption.weight(.semibold)` (`Common.swift:3612-3619`).
    func legacyMarkFont() -> some View { font(.caption.weight(.semibold)) }
}

/// The pinned-topic icon of a topic row: legacy's `stickyAccentColor` (#1848).
struct PinnedTopicIcon: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isOnSelectedTopicRow) private var isOnSelectedTopicRow

    var body: some View {
        Image(systemName: "pin.fill")
            .legacyMarkFont()
            .foregroundStyle(isOnSelectedTopicRow ? SelectedTopicRow.text : LegacyRowCues.pinColor(dark: colorScheme == .dark))
            .accessibilityLabel("Post-it")
    }
}

/// The lock of a closed topic's row, in the row's secondary colour (`Common.swift:3617-3621`).
struct ClosedTopicIcon: View {
    var body: some View {
        Image(systemName: "lock.fill").legacyMarkFont().rowSecondaryStyle().accessibilityLabel("Fermé")
    }
}

extension View {
    /// A row's secondary colour (lock, info line, detail text): white at 82 % on the open topic's row (`secondaryForegroundColor`,
    /// `Common.swift:3391-3393` @ 87fe0d1c).
    func rowSecondaryStyle() -> some View { modifier(RowSecondaryStyle()) }
}

private struct RowSecondaryStyle: ViewModifier {
    @Environment(\.isOnSelectedTopicRow) private var isOnSelectedTopicRow

    func body(content: Content) -> some View {
        content.foregroundStyle(isOnSelectedTopicRow ? AnyShapeStyle(SelectedTopicRow.secondaryText) : AnyShapeStyle(.secondary))
    }
}
