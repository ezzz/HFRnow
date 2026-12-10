import SwiftUI

// Port of HFRswift/Swift/Common.swift (MenuActionLabel, `:3222-3277`) @ 87fe0d1c. Differences: legacy draws each icon as an
// original-rendered image (`withTintColor(.label / .systemRed, renderingMode: .alwaysOriginal)`) and the title in `.primary` /
// red; here the same result comes from the tint of the menu's content, one modifier per menu instead of one label per entry.
// Operator rule of 2026-11-14 (#897): in every menu the icons take the label colour (white in dark), which stays readable whatever
// the accent or the theme, and only a destructive entry is red, icon and label. A `Picker(.menu)` shows a checkmark, no icon, and
// is left alone. If a device check shows an icon still in the accent, draw it as legacy does (original-rendered image).
extension View {
    /// The content of a menu (`.contextMenu`, `Menu`, a toolbar's « ⋯ » item), its icons in the label colour. SwiftUI draws a menu
    /// item's icon in the inherited tint, and the app tints every screen with the accent (`appTheme`), so a menu that does not apply
    /// this shows cyan icons, a theme's accent included (#897). Applied to the content, never to the `Menu` itself, so its label
    /// (the « ⋯ » glyph, a pill) keeps the accent. `MenuStyleSourceTests` fails a menu that leaves it out.
    func menuItemsInLabelColor() -> some View { tint(Color(uiColor: .label)) }

    /// A destructive menu entry's icon, red like its label: `role: .destructive` reddens the label only while the tint is the accent
    /// or the label colour (#897). Goes on the `Button`, after `menuItemsInLabelColor()` of the content (the nearest tint wins).
    func destructiveMenuItem() -> some View { tint(.red) }
}
