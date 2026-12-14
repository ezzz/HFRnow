import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor @Suite(.timeLimit(.minutes(5)))
struct AppIconSettingsModelTests {
    private typealias FakeSwitcher = FakeIconSwitcher

    @Test func emptyStoreShowsTheDefaultIcon() {
        #expect(AppIconSettingsModel(store: InMemorySettingsStore(), switcher: FakeSwitcher()).selection == .superblue)
    }

    @Test func everyLegacyValueIsAnOptionWithItsLegacyIconName() {
        // HFRswift/Swift/AppSettingsView.swift:34-83 @ 87fe0d1c.
        let legacy: [String: String?] = [
            "superblue": nil, "classic": "Icon-CLASSIC", "classic-red": "Icon-CLASSIC-RED", "redface": "Icon-REDFACE",
            "redface-blue": "Icon-REDFACEBLUE", "beta": "Icon-BETA", "blue": "Icon-BLUE", "white": "Icon-WHITE"
        ]
        for (key, name) in legacy {
            let model = AppIconSettingsModel(store: InMemorySettingsStore(["icon": .string(key)]), switcher: FakeSwitcher(current: name))
            #expect(model.selection.rawValue == key)
            #expect(model.selection.alternateIconName == name)
        }
    }

    /// A choice that no longer exists (an icon a former build offered, one from a newer build, a mangled value): ignored on read,
    /// never an error, the default shows and the store is left as it is.
    @Test(arguments: ["former-icon", "former-pack-icon", "from-the-future", "SUPERBLUE", " blue", ""])
    func aStoredIconThatDoesNotExistShowsTheDefault(raw: String) {
        let store = InMemorySettingsStore(["icon": .string(raw)])
        let model = AppIconSettingsModel(store: store, switcher: FakeSwitcher())
        #expect(AppIconOption(rawValue: raw) == nil)
        #expect(model.selection == .superblue)
        #expect(model.errorMessage == nil)
        #expect(store.rawValue(forKey: "icon") == .string(raw))
    }

    /// A stored value of another type (a number, a flag) reads as the default too.
    @Test func aStoredIconOfAnotherTypeShowsTheDefault() {
        for value in [SettingRawValue.int(3), .bool(true)] {
            let model = AppIconSettingsModel(store: InMemorySettingsStore(["icon": value]), switcher: FakeSwitcher())
            #expect(model.selection == .superblue)
        }
    }

    /// The system may still report the name of an alternate icon that no longer ships: it reads as the stored choice or the default.
    @Test(arguments: ["Icon-FORMER", "Icon-Unknown", "", "icon-blue"])
    func aSystemIconNameThatDoesNotExistShowsTheDefault(name: String) {
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: FakeSwitcher(current: name))
        #expect(model.selection == .superblue)
    }

    @Test func aStoredIconThatDoesNotExistDoesNotBlockChoosingAnotherOne() async {
        let store = InMemorySettingsStore(["icon": .string("former-icon")])
        let switcher = FakeSwitcher(current: "Icon-FORMER")
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        #expect(model.selection == .superblue)
        await model.select(.blue)
        #expect(switcher.applied == ["Icon-BLUE"])
        #expect(store.rawValue(forKey: "icon") == .string("blue"))
    }

    @Test func choosingAnIconAppliesItThenWritesTheLegacyKey() async {
        let store = InMemorySettingsStore()
        let switcher = FakeSwitcher()
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        await model.select(.redface)
        #expect(switcher.applied == ["Icon-REDFACE"])
        #expect(model.selection == .redface)
        #expect(store.rawValue(forKey: "icon") == .string("redface"))
        await model.select(.superblue)
        #expect(switcher.applied == ["Icon-REDFACE", nil])
        #expect(store.rawValue(forKey: "icon") == .string("superblue"))
    }

    @Test func aRefusalKeepsTheSelectionAndTheStoreAndReportsTheSystemMessage() async {
        let store = InMemorySettingsStore()
        let switcher = FakeSwitcher()
        switcher.fails = true
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        await model.select(.redface)
        #expect(model.selection == .superblue)
        #expect(store.rawValue(forKey: "icon") == nil)
        #expect(model.errorMessage?.isEmpty == false)
    }

    @Test func nothingHappensWhereAlternateIconsAreUnsupported() async {
        let switcher = FakeSwitcher()
        switcher.supportsAlternateIcons = false
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: switcher)
        #expect(!model.isAvailable)
        await model.select(.redface)
        #expect(switcher.applied.isEmpty)
        #expect(model.selection == .superblue)
    }

    @Test func aSecondChoiceWhileOneIsApplyingIsIgnored() async {
        let switcher = FakeSwitcher()
        switcher.suspends = true
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: switcher)
        let first = Task { await model.select(.redface) }
        while switcher.gate == nil { await Task.yield() }
        #expect(model.isSwitching)
        await model.select(.redface)
        switcher.gate?.resume()
        await first.value
        #expect(switcher.applied == ["Icon-REDFACE"])
        #expect(!model.isSwitching)
        #expect(model.errorMessage == nil)
    }

    @Test func theCheckedRowFollowsTheSystemNotAStaleStoreAndCanBeReapplied() async {
        // Legacy wrote the key before applying: a refused switch left `classic` stored while the primary icon shows.
        let store = InMemorySettingsStore(["icon": .string("classic")])
        let switcher = FakeSwitcher(current: nil)
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        #expect(model.selection == .superblue)
        await model.select(.classic)
        #expect(switcher.applied == ["Icon-CLASSIC"])
        #expect(model.selection == .classic)
    }

    @Test func anUnknownStoredValueWhileAnAlternateIsActiveCanRestoreThePrimary() async {
        let store = InMemorySettingsStore(["icon": .string("from-the-future")])
        let switcher = FakeSwitcher(current: "Icon-BLUE")
        let model = AppIconSettingsModel(store: store, switcher: switcher)
        #expect(model.selection == .blue)
        await model.select(.superblue)
        #expect(switcher.applied == [nil])
    }

    /// The system still shows an icon that is no option (one that no longer ships): the picker reads « Défaut », and choosing it
    /// applies the primary icon rather than being taken for a no-op.
    @Test func choosingTheDefaultWhileTheSystemShowsAnUnknownIconAppliesThePrimaryIcon() async {
        let switcher = FakeSwitcher(current: "Icon-FORMER")
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: switcher)
        #expect(model.selection == .superblue)
        await model.select(.superblue)
        #expect(switcher.applied == [nil])
        #expect(switcher.alternateIconName == nil)
    }

    @Test func choosingTheIconTheSystemAlreadyShowsAppliesNothing() async {
        let switcher = FakeSwitcher(current: "Icon-BLUE")
        let model = AppIconSettingsModel(store: InMemorySettingsStore(), switcher: switcher)
        await model.select(.blue)
        #expect(switcher.applied.isEmpty)
    }

    @Test func aSystemIconNameNoOptionKnowsFallsBackToTheStore() {
        let store = InMemorySettingsStore(["icon": .string("beta")])
        #expect(AppIconSettingsModel(store: store, switcher: FakeSwitcher(current: "Icon-Other")).selection == .beta)
    }
}
