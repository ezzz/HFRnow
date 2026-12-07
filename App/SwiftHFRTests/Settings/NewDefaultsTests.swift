import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1663 (operator, 2026-12-04): a device with nothing stored opens with « H plein cadre » and « OG clair »; one with a stored or
/// imported choice keeps it.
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

    @Test func aFreshStoreOpensOnOGClairAndWritesNothing() {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        #expect(model.theme.id == ThemeDefinition.defaultID && model.theme.id == "og-clair")
        #expect(model.themeID == nil)
        #expect(store.rawValue(forKey: "theme_id") == nil)
    }

    @Test(arguments: ["legacy", "og-gris", "swift"])
    func aStoredThemeIsKept(id: String) {
        let model = ThemeSettingsModel(store: InMemorySettingsStore(["theme_id": .string(id)]))
        #expect(model.theme.id == id)
    }

    @Test func anUpgradeThatHoldsALookKeepsLegacyThroughTheMigration() {
        let store = InMemorySettingsStore(["auto_theme": .int(0), "theme": .int(1)])
        DefaultLookMigration.run(on: store)
        #expect(ThemeSettingsModel(store: store).theme.isLegacy)
        #expect(ThemeSettingsModel(store: store).mode == .dark)
    }

    @Test func aFreshInstallThroughTheMigrationOpensOnOGClair() {
        let store = InMemorySettingsStore()
        DefaultLookMigration.run(on: store)
        #expect(ThemeSettingsModel(store: store).theme.id == "og-clair")
    }
}
