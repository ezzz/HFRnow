import SwiftUI

// Port of HFRswift/Swift/Common.swift (stickyAccentColor :894-899, unreadBadgeTextColor :906-908, unreadBadgeBackgroundColor :910-915,
// pin Image :3611-3616, unread capsule Text :3629-3638) @ 87fe0d1c. Differences: under Legacy only (operator, 2026-12-09, #1848, option a);
// the selected row's white pin and capsule (`:3371-3384`) are not ported: legacy draws them over a solid dark fill, SwiftHFR's
// selected row is a light accent tint (`ListLook.rowBackground`), where white cannot be read (GAP row of #1848).
/// Legacy's own pin and unread-pages capsule, drawn under the Legacy theme even where less readable than the #646 contrast
/// colours; a gallery theme keeps its tokens (`pin`, `unread`, `onUnread`).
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

    /// Whether a selected row recolours the pin and capsule white, as legacy over its solid dark fill: not here (see the header).
    static let selectedRowOverridesColours = false
}

/// The unread-pages capsule of a topic row: legacy's own under the Legacy theme, the shared `BadgeCapsule` (a theme's `unread`
/// and `onUnread`, else the #646 contrast colours) under any other.
struct UnreadPagesCapsule: View {
    let text: String
    /// Legacy's `isVisited`: the row is not drawn bold.
    let isVisited: Bool
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if appearance.themeVariants == nil {
            let dark = colorScheme == .dark
            Text(text)
                .scaledFont(.caption2)
                .bold()
                .padding(.horizontal, LegacyRowCues.capsuleHorizontalPadding)
                .padding(.vertical, LegacyRowCues.capsuleVerticalPadding)
                .frame(minWidth: LegacyRowCues.capsuleMinimumWidth)
                .background(Capsule().fill(LegacyRowCues.capsuleFill(dark: dark, isVisited: isVisited).color))
                .foregroundStyle(LegacyRowCues.capsuleTextIsBlack(dark: dark) ? Color.black : Color.white)
        } else {
            BadgeCapsule(text: text, isBold: true)
        }
    }
}

extension View {
    /// The pin's and lock's font under Legacy, `.caption.weight(.semibold)` (`Common.swift:3612-3619`); a theme keeps the system's.
    func legacyMarkFont() -> some View { modifier(LegacyMarkFont()) }
}

private struct LegacyMarkFont: ViewModifier {
    @Environment(\.themeAppearance) private var appearance

    @ViewBuilder func body(content: Content) -> some View {
        if appearance.themeVariants == nil { content.font(.caption.weight(.semibold)) } else { content }
    }
}

/// The pinned-topic icon of a topic row: legacy's `stickyAccentColor` under the Legacy theme, a theme's `pin` token (else its
/// fixed colour per appearance, 3:1 on its rows) under any other (#1848).
struct PinnedTopicIcon: View {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Image(systemName: "pin.fill")
            .legacyMarkFont()
            .foregroundStyle(appearance.themePin.map { Color(uiColor: $0) } ?? LegacyRowCues.pinColor(dark: colorScheme == .dark))
            .accessibilityLabel("Post-it")
    }
}
