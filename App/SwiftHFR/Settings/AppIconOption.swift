import Foundation
import HFRStorage

/// A group of the icon picker (ICONS.md §2).
enum AppIconPack: String, CaseIterable, Identifiable, Sendable {
    case legacy
    case beta
    case xface
    case season
    case glass

    var id: String { rawValue }

    /// Section title.
    var title: String {
        switch self {
        case .legacy: "Legacy"
        case .beta: "Beta"
        case .xface: "X-face"
        case .season: "Saisons"
        case .glass: "Liquid Glass"
        }
    }
}

/// The days of the year an icon is offered, both ends included (ICONS.md §2: Noël is 01/12 to 26/12). A window whose start is
/// after its end wraps the new year.
struct IconWindow: Equatable, Sendable {
    let startMonth: Int
    let startDay: Int
    let endMonth: Int
    let endDay: Int

    /// True when the calendar day of `date` is inside the window, in the calendar's time zone. The day is the Gregorian one: an
    /// Islamic, Hebrew or Persian device calendar never moves the window (#1199).
    func contains(_ date: Date, calendar: Calendar) -> Bool {
        let day = Self.gregorian(in: calendar.timeZone).dateComponents([.month, .day], from: date)
        let value = (day.month ?? 0) * 100 + (day.day ?? 0)
        let start = startMonth * 100 + startDay
        let end = endMonth * 100 + endDay
        return start <= end ? (start...end).contains(value) : (value >= start || value <= end)
    }

    /// The year in which the last occurrence of the window ended on or before `date`: what a "window already answered" mark is
    /// keyed on, so a launch on 03/01 belongs to the Noël that ended the previous 26/12.
    func lastEndYear(before date: Date, calendar: Calendar) -> Int {
        let parts = Self.gregorian(in: calendar.timeZone).dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let today = (parts.month ?? 0) * 100 + (parts.day ?? 0)
        return today >= endMonth * 100 + endDay ? year : year - 1
    }

    /// A Gregorian calendar in `timeZone`, whatever the device's calendar.
    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

// Port of HFRswift/Swift/AppSettingsView.swift (AppIconOption, lines 33-83) @ 87fe0d1c. Differences: the art is the layered `.icon` of
// each legacy set (redone or reused by the Mac art PR, same names); `redface3dbig` is new (`Icon-RedFace3DBig`, no legacy value);
// packs, date windows and the seasonal icons are new (GAP-148, LOT-189); the X-face, Halloween, spring, summer and winter
// icons, Orange, Classique Blue and Beta rouge are the art of LOT-190 (#731); the Liquid Glass pack is new (#1409, #1618).
// The `.icon` names live here only: a redrawn icon swaps in under the same name with no code change; adding an icon is a new case
// here (raw value, title, name, pack, window) plus its `.icon`, its previews and its name in the build settings (ICONS.md §5).
/// One choice of the icon picker.
enum AppIconOption: String, CaseIterable, Identifiable, Sendable {
    /// The legacy "Défaut" (key `superblue`, art `Icon-RedFace3D`). An alternate icon since #1663: the primary icon is `glassH`.
    case superblue
    case classic
    case classicRed = "classic-red"
    case redface
    case redfaceBlue = "redface-blue"
    case beta
    case blue
    case white
    case redface3dbig
    case noelRedface = "noel-redface"
    case noelHfr = "noel-hfr"
    case classicBlue = "classic-blue"
    case orange
    case betaRed = "beta-red"
    case xface
    case xfacePride = "xface-pride"
    case xfacePrideOutline = "xface-pride-outline"
    case xfaceGradientLight = "xface-gradient-light"
    case xfaceGradientDark = "xface-gradient-dark"
    case xfaceGold = "xface-gold"
    case xfaceGoldOnBlack = "xface-gold-on-black"
    case xfaceGoldOutline = "xface-gold-outline"
    case xface5250 = "xface-5250"
    case xfaceNegative = "xface-negative"
    case xfaceNegativeInverted = "xface-negative-inverted"
    case xfaceSunset = "xface-sunset"
    case halloweenJack = "halloween-jack"
    case halloweenHfr = "halloween-hfr"
    case spring
    case summer
    case winter
    case glassH = "glass-h"
    case glassFaceRing = "glass-face-ring"
    case glassFaceDisc = "glass-face-disc"
    case glassDefault = "glass-default"
    case glassRedfaceBlue = "glass-redface-blue"

    var id: String { rawValue }

    /// The icon of a device with nothing stored (#1663, operator 2026-12-04): « H plein cadre », the primary `AppIcon`.
    static let defaultOption: AppIconOption = .glassH

    /// Picker label (legacy titles).
    var title: String {
        switch self {
        case .superblue: "Défaut"
        case .classic: "Classique Yellow"
        case .classicRed: "Classique Red"
        case .redface: "REDFACE"
        case .redfaceBlue: "REDFACE Blue"
        case .beta: "Beta"
        case .blue: "Blue"
        case .white: "White"
        case .redface3dbig: "REDFACE 3D Big"
        case .noelRedface: "Noël REDFACE"
        case .noelHfr: "Noël HFR"
        case .classicBlue: "Classique Blue"
        case .orange: "Orange"
        case .betaRed: "Beta rouge"
        case .xface: "X-face"
        case .xfacePride: "Fierté"
        case .xfacePrideOutline: "Fierté contour"
        case .xfaceGradientLight: "Dégradé clair"
        case .xfaceGradientDark: "Dégradé sombre"
        case .xfaceGold: "Or"
        case .xfaceGoldOnBlack: "Or sur noir"
        case .xfaceGoldOutline: "Or contour"
        case .xface5250: "Terminal 5250"
        case .xfaceNegative: "Négatif"
        case .xfaceNegativeInverted: "Négatif inversé"
        case .xfaceSunset: "Coucher de soleil"
        case .halloweenJack: "Halloween citrouille"
        case .halloweenHfr: "Halloween HFR"
        case .spring: "Printemps"
        case .summer: "Été"
        case .winter: "Hiver"
        case .glassH: "H plein cadre"
        case .glassFaceRing: "Face anneau"
        case .glassFaceDisc: "Face disque"
        case .glassDefault: "Défaut Liquid Glass"
        case .glassRedfaceBlue: "REDFACE Blue Liquid Glass"
        }
    }

    /// The name given to `setAlternateIconName`; nil is the primary icon, `Icon-GLASS-H` since #1663 (so a fresh install shows it
    /// with no system alert; `superblue` is an alternate named after its art). Each matches an `.icon` in `App/SwiftHFR/` and
    /// `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`; the legacy ones are the legacy names (`alternateIconName`, :64-83).
    var alternateIconName: String? {
        switch self {
        case .superblue: "Icon-RedFace3D"
        case .classic: "Icon-CLASSIC"
        case .classicRed: "Icon-CLASSIC-RED"
        case .redface: "Icon-REDFACE"
        case .redfaceBlue: "Icon-REDFACEBLUE"
        case .beta: "Icon-BETA"
        case .blue: "Icon-BLUE"
        case .white: "Icon-WHITE"
        case .redface3dbig: "Icon-RedFace3DBig"
        case .noelRedface: "Icon-NOEL-REDFACE"
        case .noelHfr: "Icon-NOEL-HFR"
        case .classicBlue: "Icon-CLASSIC-BLUE"
        case .orange: "Icon-ORANGE"
        case .betaRed: "Icon-BETA-RED"
        case .xface: "Icon-XFACE"
        case .xfacePride: "Icon-XFACE-PRIDE"
        case .xfacePrideOutline: "Icon-XFACE-PRIDE-OUTLINE"
        case .xfaceGradientLight: "Icon-XFACE-GRADIENT-LIGHT"
        case .xfaceGradientDark: "Icon-XFACE-GRADIENT-DARK"
        case .xfaceGold: "Icon-XFACE-GOLD"
        case .xfaceGoldOnBlack: "Icon-XFACE-GOLD-ON-BLACK"
        case .xfaceGoldOutline: "Icon-XFACE-GOLD-OUTLINE"
        case .xface5250: "Icon-XFACE-5250"
        case .xfaceNegative: "Icon-XFACE-NEGATIVE"
        case .xfaceNegativeInverted: "Icon-XFACE-NEGATIVE-INVERTED"
        case .xfaceSunset: "Icon-XFACE-SUNSET"
        case .halloweenJack: "Icon-HALLOWEEN-JACK"
        case .halloweenHfr: "Icon-HALLOWEEN-HFR"
        case .spring: "Icon-SPRING"
        case .summer: "Icon-SUMMER"
        case .winter: "Icon-WINTER"
        case .glassH: nil
        case .glassFaceRing: "Icon-GLASS-FACE-RING"
        case .glassFaceDisc: "Icon-GLASS-FACE-DISC"
        case .glassDefault: "Icon-GLASS-DEFAULT"
        case .glassRedfaceBlue: "Icon-GLASS-REDFACE-BLUE"
        }
    }

    /// The picker group.
    var pack: AppIconPack {
        switch self {
        case .superblue, .classic, .classicRed, .classicBlue, .redface, .redfaceBlue, .blue, .white, .orange, .redface3dbig: .legacy
        case .beta, .betaRed: .beta
        case .xface, .xfacePride, .xfacePrideOutline, .xfaceGradientLight, .xfaceGradientDark, .xfaceGold, .xfaceGoldOnBlack,
             .xfaceGoldOutline, .xface5250, .xfaceNegative, .xfaceNegativeInverted, .xfaceSunset:
            .xface
        case .noelRedface, .noelHfr, .halloweenJack, .halloweenHfr, .spring, .summer, .winter: .season
        case .glassH, .glassFaceRing, .glassFaceDisc, .glassDefault, .glassRedfaceBlue: .glass
        }
    }

    /// The days the icon is offered; nil is all year.
    var window: IconWindow? {
        switch self {
        case .noelRedface, .noelHfr: IconWindow(startMonth: 12, startDay: 1, endMonth: 12, endDay: 26)
        case .halloweenJack, .halloweenHfr: IconWindow(startMonth: 10, startDay: 1, endMonth: 10, endDay: 31)
        default: nil
        }
    }

    /// The `.icon` bundle the option's art lives in (the primary icon is `Icon-GLASS-H` since #1663, `Icon-RedFace3D` before, #581).
    var iconBundleName: String { alternateIconName ?? "Icon-GLASS-H" }

    /// The preview image set in `Assets.xcassets/IconPreviews/`, rendered from the `.icon` by `scripts/icon-previews.sh` (the system
    /// has no API to read an alternate icon's image). Convention: `IconPreview-` + the `.icon` bundle name.
    var previewImageName: String { "IconPreview-\(iconBundleName)" }

    /// True when the option can be chosen on `date`.
    func isOffered(on date: Date, calendar: Calendar) -> Bool {
        window?.contains(date, calendar: calendar) ?? true
    }
}

/// The five Liquid Glass icons dropped by #1651 (Beta, Fierté, Dégradé clair and sombre, Or sur noir): their stored raw value no
/// longer decodes, so it shows the default, and the system's alternate icon is put back to the default once.
enum RemovedAppIcons {
    /// The raw values the store may still hold for a removed icon.
    static let rawValues: Set<String> = [
        "glass-beta", "glass-xface-pride", "glass-xface-gradient-light", "glass-xface-gradient-dark", "glass-xface-gold-on-black"
    ]
    /// The alternate icon names the system may still report for a removed icon.
    static let alternateIconNames: Set<String> = [
        "Icon-GLASS-BETA", "Icon-GLASS-XFACE-PRIDE", "Icon-GLASS-XFACE-GRADIENT-LIGHT", "Icon-GLASS-XFACE-GRADIENT-DARK",
        "Icon-GLASS-XFACE-GOLD-ON-BLACK"
    ]

    /// Puts the default icon (the primary one, `glassH`) back when the store or the system still holds a removed one, then writes the
    /// option shown to the store so it does not run again. A refusal of the system leaves the store as it is: the next launch
    /// tries again. An unknown value (a newer build's icon) is left alone.
    @MainActor
    static func resetIfNeeded(store: any SettingsStore, switcher: any AlternateIconSwitching) async {
        guard switcher.supportsAlternateIcons else { return }
        let storedRemoved = rawValues.contains(store.value(for: SettingKey.appIconName))
        let previousRemoved = store.value(for: SettingKey.appIconPrevious).map(rawValues.contains) ?? false
        let systemRemoved = switcher.alternateIconName.map(alternateIconNames.contains) ?? false
        guard storedRemoved || previousRemoved || systemRemoved else { return }
        if systemRemoved {
            do { try await switcher.setAlternateIconName(nil) } catch { return }
        }
        if storedRemoved || systemRemoved {
            store.set(AppIconOption.current(store: store, switcher: switcher).rawValue, for: SettingKey.appIconName)
        }
        if previousRemoved { store.set(nil, for: SettingKey.appIconPrevious) }
    }
}

/// #1663: the primary `AppIcon` became `Icon-GLASS-H` and « Défaut » (`superblue`) an alternate, so a build that updates over one
/// whose member chose « Défaut » on purpose (`icon` = `superblue`) would show « H plein cadre » on the Home Screen while the store
/// says otherwise. This puts the chosen icon back, once: the system asks for it with its own alert, only for those members.
/// A store with no `icon` (nothing chosen) takes the new default, as a fresh install does.
enum PrimaryIconSwapMigration {
    /// Applies the alternate icon of a stored `superblue` when the system still shows the primary icon. A refusal changes nothing:
    /// the next launch tries again, and the picker shows what the system shows.
    @MainActor
    static func runIfNeeded(store: any SettingsStore, switcher: any AlternateIconSwitching) async {
        guard switcher.supportsAlternateIcons, switcher.alternateIconName == nil,
              store.rawValue(forKey: SettingKey.appIconName.key) == .string(AppIconOption.superblue.rawValue) else { return }
        try? await switcher.setAlternateIconName(AppIconOption.superblue.alternateIconName)
    }
}
