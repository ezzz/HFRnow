import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1663 (operator, 2026-12-04): a device with nothing stored opens with « H plein cadre »; one with a stored or imported choice
/// keeps it. Its « OG clair » default theme went with the gallery (#1900): every device opens on legacy's theme settings.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct NewDefaultsTests {
    // MARK: Icon

    @Test func theDefaultIconIsThePrimaryGlassH() {
        #expect(AppIconOption.defaultOption == .glassH)
        #expect(AppIconOption.glassH.alternateIconName == nil)
        #expect(AppIconOption.glassH.iconBundleName == "Icon-GLASS-H")
        #expect(AppIconOption.superblue.alternateIconName == "Icon-RedFace3D")
        // Raw values are unchanged, so a stored choice stays valid.
        #expect(AppIconOption.superblue.rawValue == "superblue" && AppIconOption.glassH.rawValue == "glass-h")
    }

    @Test func exactlyOneOptionIsThePrimaryIcon() {
        #expect(AppIconOption.allCases.filter { $0.alternateIconName == nil } == [.glassH])
    }

    @Test func theBuiltPrimaryIconIsGlassH() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        #expect(primary?["CFBundleIconName"] as? String == "Icon-GLASS-H")
    }

    @Test func aFreshStoreShowsGlassHAndAppliesNothing() async {
        let store = InMemorySettingsStore()
        let switcher = FakeIconSwitcher()
        #expect(AppIconSettingsModel(store: store, switcher: switcher).selection == .glassH)
        await PrimaryIconSwapMigration.runIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied.isEmpty, "no system alert at the first launch")
        #expect(store.rawValue(forKey: "icon") == nil)
    }

    @Test func aStoredDefautIconIsPutBackOnTheHomeScreenOnce() async {
        let store = InMemorySettingsStore(["icon": .string("superblue")])
        let switcher = FakeIconSwitcher(current: nil)
        await PrimaryIconSwapMigration.runIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied == ["Icon-RedFace3D"])
        #expect(AppIconSettingsModel(store: store, switcher: switcher).selection == .superblue)
        await PrimaryIconSwapMigration.runIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied == ["Icon-RedFace3D"], "the second launch does nothing")
    }

    @Test func aRefusedPutBackIsTriedAgainAtTheNextLaunch() async {
        let store = InMemorySettingsStore(["icon": .string("superblue")])
        let switcher = FakeIconSwitcher(current: nil)
        switcher.fails = true
        await PrimaryIconSwapMigration.runIfNeeded(store: store, switcher: switcher)
        switcher.fails = false
        await PrimaryIconSwapMigration.runIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied == ["Icon-RedFace3D"])
    }

    @Test(arguments: [("classic", "Icon-CLASSIC"), ("glass-default", "Icon-GLASS-DEFAULT"), ("glass-h", nil), ("from-the-future", nil)])
    func everyOtherStoredChoiceIsLeftAlone(raw: String, current: String?) async {
        let store = InMemorySettingsStore(["icon": .string(raw)])
        let switcher = FakeIconSwitcher(current: current)
        await PrimaryIconSwapMigration.runIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied.isEmpty, "\(raw)")
        #expect(store.rawValue(forKey: "icon") == .string(raw), "\(raw)")
    }

    // MARK: Theme

    /// Legacy's defaults (`AppSettingsView.swift:14-18, 101-103` @ 87fe0d1c): follow iOS, light when manual; nothing written.
    @Test func aFreshStoreOpensOnLegacysThemeAndWritesNothing() {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        #expect(model.autoTheme == .system && model.manualTheme == .light)
        #expect(model.appearance == .standard)
        for key in ["auto_theme", "theme", "theme_id"] {
            #expect(store.rawValue(forKey: key) == nil, "\(key)")
        }
    }

    /// An upgrade keeps its stored look: a manual dark theme stays dark, whatever gallery theme `theme_id` named.
    @Test(arguments: ["legacy", "og-clair", "og-gris", "swift", "retro-5250"])
    func anUpgradeKeepsItsStoredLook(id: String) {
        let store = InMemorySettingsStore(["auto_theme": .int(0), "theme": .int(1), "theme_id": .string(id)])
        let model = ThemeSettingsModel(store: store)
        #expect(model.autoTheme == .manual && model.manualTheme == .dark)
        #expect(model.preferredColorScheme == .dark)
    }
}
