import HFRStorage
@testable import SwiftHFR
import Testing

/// #1651: a user who chose one of the five dropped Liquid Glass icons is put back on the default, once.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct AppIconRemovedResetTests {
    private static let removed: [(raw: String, name: String)] = [
        ("glass-beta", "Icon-GLASS-BETA"), ("glass-xface-pride", "Icon-GLASS-XFACE-PRIDE"),
        ("glass-xface-gradient-light", "Icon-GLASS-XFACE-GRADIENT-LIGHT"),
        ("glass-xface-gradient-dark", "Icon-GLASS-XFACE-GRADIENT-DARK"),
        ("glass-xface-gold-on-black", "Icon-GLASS-XFACE-GOLD-ON-BLACK")
    ]

    @Test func aRemovedStoredValueShowsTheDefaultAndResetsTheSystemIconOnce() async {
        for row in Self.removed { await checkReset(row) }
    }

    private func checkReset(_ row: (raw: String, name: String)) async {
        let store = InMemorySettingsStore(["icon": .string(row.raw)])
        let switcher = FakeIconSwitcher(current: row.name)
        #expect(AppIconSettingsModel(store: store, switcher: switcher).selection == .superblue)
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied == [nil], "\(row.raw)")
        #expect(store.rawValue(forKey: "icon") == .string("superblue"), "\(row.raw)")
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied == [nil], "the second launch does nothing")
    }

    @Test func aRemovedStoredValueWithTheSystemAlreadyOnTheDefaultOnlyFixesTheStore() async {
        let store = InMemorySettingsStore(["icon": .string("glass-beta")])
        let switcher = FakeIconSwitcher()
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied.isEmpty)
        #expect(store.rawValue(forKey: "icon") == .string("superblue"))
    }

    @Test func aRefusedResetLeavesTheStoreSoTheNextLaunchTriesAgain() async {
        let store = InMemorySettingsStore(["icon": .string("glass-beta")])
        let switcher = FakeIconSwitcher(current: "Icon-GLASS-BETA")
        switcher.fails = true
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
        #expect(store.rawValue(forKey: "icon") == .string("glass-beta"))
        switcher.fails = false
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied == [nil])
        #expect(store.rawValue(forKey: "icon") == .string("superblue"))
    }

    @Test func aKeptIconAnAbsentValueAndAnUnknownValueAreLeftAlone() async {
        for (raw, current): (String?, String?) in [("glass-default", "Icon-GLASS-DEFAULT"), (nil, nil), ("from-the-future", nil)] {
            let store = InMemorySettingsStore(raw.map { ["icon": .string($0)] } ?? [:])
            let switcher = FakeIconSwitcher(current: current)
            await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
            #expect(switcher.applied.isEmpty, "\(raw ?? "nil")")
            #expect(store.rawValue(forKey: "icon") == raw.map { SettingRawValue.string($0) }, "\(raw ?? "nil")")
        }
    }

    @Test func aRemovedPreviousIconIsForgotten() async {
        let store = InMemorySettingsStore(["icon": .string("noel-hfr"), "icon_previous": .string("glass-beta")])
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: FakeIconSwitcher(current: "Icon-NOEL-HFR"))
        #expect(store.rawValue(forKey: "icon_previous") == nil)
        #expect(store.rawValue(forKey: "icon") == .string("noel-hfr"))
    }

    @Test func noResetWhereTheSystemHasNoAlternateIcons() async {
        let store = InMemorySettingsStore(["icon": .string("glass-beta")])
        let switcher = FakeIconSwitcher(current: "Icon-GLASS-BETA")
        switcher.supportsAlternateIcons = false
        await RemovedAppIcons.resetIfNeeded(store: store, switcher: switcher)
        #expect(switcher.applied.isEmpty)
    }
}
