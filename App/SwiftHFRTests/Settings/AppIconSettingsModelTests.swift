import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor @Suite(.timeLimit(.minutes(5)))
struct AppIconSettingsModelTests {
    private typealias FakeSwitcher = FakeIconSwitcher

    @Test func emptyStoreShowsTheDefaultIcon() {
        #expect(AppIconSettingsModel(store: InMemorySettingsStore(), switcher: FakeSwitcher()).selection == .glassH)
    }

    @Test func aStoredLegacyValueWithArtIsShown() {
        let store = InMemorySettingsStore(["icon": .string("redface3dbig")])
        #expect(AppIconSettingsModel(store: store, switcher: FakeSwitcher(current: "Icon-RedFace3DBig")).selection == .redface3dbig)
    }

    @Test func everyLegacyValueIsAnOptionWithItsLegacyIconName() {
        let legacy: [String: String?] = [
            "superblue": "Icon-RedFace3D", "classic": "Icon-CLASSIC", "classic-red": "Icon-CLASSIC-RED", "redface": "Icon-REDFACE",
            "redface-blue": "Icon-REDFACEBLUE", "beta": "Icon-BETA", "blue": "Icon-BLUE", "white": "Icon-WHITE"
        ]
        for (key, name) in legacy {
            let model = AppIconSettingsModel(store: InMemorySettingsStore(["icon": .string(key)]), switcher: FakeSwitcher(current: name))
            #expect(model.selection.rawValue == key)
            #expect(model.selection.alternateIconName == name)
        }
    }

    @Test func anUnknownStoredValueShowsTheDefaultAndStaysInTheStore() async {
        let store = InMemorySettingsStore(["icon": .string("from-the-future")])
        let model = AppIconSettingsModel(store: store, switcher: FakeSwitcher())
        #expect(model.selection == .glassH)
        await model.select(.glassH)
        #expect(store.rawValue(forKey: "icon") == .string("from-the-future"))
    }

    @Test func choosingAnIconAppliesItThenWritesTheLegacyKey() async {
        let store = InMemorySettingsStore()
        let switcher = FakeSwitcher()
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        await model.select(.redface3dbig)
        #expect(switcher.applied == ["Icon-RedFace3DBig"])
        #expect(model.selection == .redface3dbig)
        #expect(store.rawValue(forKey: "icon") == .string("redface3dbig"))
        await model.select(.superblue)
        #expect(switcher.applied == ["Icon-RedFace3DBig", "Icon-RedFace3D"])
        #expect(store.rawValue(forKey: "icon") == .string("superblue"))
        await model.select(.glassH)
        #expect(switcher.applied == ["Icon-RedFace3DBig", "Icon-RedFace3D", nil])
        #expect(store.rawValue(forKey: "icon") == .string("glass-h"))
    }

    @Test func aRefusalKeepsTheSelectionAndTheStoreAndReportsInFrench() async {
        let store = InMemorySettingsStore()
        let switcher = FakeSwitcher()
        switcher.fails = true
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        await model.select(.redface3dbig)
        #expect(model.selection == .glassH)
        #expect(store.rawValue(forKey: "icon") == nil)
        #expect(model.errorMessage?.hasPrefix("Impossible de changer l’icône") == true)
    }

    @Test func nothingHappensWhereAlternateIconsAreUnsupported() async {
        let switcher = FakeSwitcher()
        switcher.supportsAlternateIcons = false
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: switcher)
        await model.select(.redface3dbig)
        #expect(switcher.applied.isEmpty)
        #expect(model.selection == .glassH)
    }

    @Test func aSecondChoiceWhileOneIsApplyingIsIgnored() async {
        let switcher = FakeSwitcher()
        switcher.suspends = true
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: switcher)
        let first = Task { await model.select(.redface3dbig) }
        while switcher.gate == nil { await Task.yield() }
        #expect(model.isSwitching)
        await model.select(.redface3dbig)
        switcher.gate?.resume()
        await first.value
        #expect(switcher.applied == ["Icon-RedFace3DBig"])
        #expect(!model.isSwitching)
        #expect(model.errorMessage == nil)
    }

    @Test func theCheckedRowFollowsTheSystemNotAStaleStoreAndCanBeReapplied() async {
        // Legacy wrote the key before applying: a refused switch left `classic` stored while the primary icon shows.
        let store = InMemorySettingsStore(["icon": .string("classic")])
        let switcher = FakeSwitcher(current: nil)
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        #expect(model.selection == .glassH)
        await model.select(.classic)
        #expect(switcher.applied == ["Icon-CLASSIC"])
        #expect(model.selection == .classic)
    }

    @Test func anUnknownStoredValueWhileAnAlternateIsActiveCanRestoreThePrimary() async {
        let store = InMemorySettingsStore(["icon": .string("from-the-future")])
        let switcher = FakeSwitcher(current: "Icon-BLUE")
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        #expect(model.selection == .blue)
        await model.select(.glassH)
        #expect(switcher.applied == [nil])
    }

    @Test func aSystemIconNameNoOptionKnowsFallsBackToTheStore() {
        let store = InMemorySettingsStore(["icon": .string("beta")])
        #expect(AppIconSettingsModel(store: store, switcher: FakeSwitcher(current: "Icon-Other")).selection == .beta)
    }
}
