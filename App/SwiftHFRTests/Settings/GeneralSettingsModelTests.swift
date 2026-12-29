import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor
struct GeneralSettingsModelTests {
    @Test func emptyStoreShowsTheLegacyDefaults() {
        let model = GeneralSettingsModel(store: InMemorySettingsStore())
        #expect(model.startupScreen == .favorites)
        #expect(model.allowsRotation)
        #expect(!model.opensLinksInDefaultBrowser)
        #expect(model.textSize == .percent100)
        #expect(!model.compactMode)
    }

    @Test func storedLegacyValuesAreShown() {
        let store = InMemorySettingsStore([
            "HFRswiftStartupScreen": .string("tab:categories"), "landscape_mode": .string("none"),
            "open_links_in_default_browser": .bool(true), "text_size_scale": .int(120), "compact_mode": .bool(true)
        ])
        let model = GeneralSettingsModel(store: store)
        #expect(model.startupScreen == .categories)
        #expect(!model.allowsRotation)
        #expect(model.opensLinksInDefaultBrowser)
        #expect(model.textSize == .percent120)
        #expect(model.compactMode)
    }

    @Test func everyChangeIsWrittenUnderItsLegacyKeyAndShape() {
        let store = InMemorySettingsStore()
        let model = GeneralSettingsModel(store: store)
        model.startupScreen = .messages
        model.allowsRotation = false
        model.opensLinksInDefaultBrowser = true
        model.textSize = .percent130
        model.compactMode = true
        #expect(store.rawValue(forKey: "HFRswiftStartupScreen") == .string("tab:messages"))
        #expect(store.rawValue(forKey: "landscape_mode") == .string("none"))
        #expect(store.rawValue(forKey: "open_links_in_default_browser") == .bool(true))
        #expect(store.rawValue(forKey: "text_size_scale") == .int(130))
        #expect(store.rawValue(forKey: "compact_mode") == .bool(true))
    }

    @Test func theTabBarOptionIsKeptAndStoredUnderItsLegacyKey() {
        let store = InMemorySettingsStore()
        let model = GeneralSettingsModel(store: store)
        #expect(model.minimizesTabBarOnScroll)
        model.minimizesTabBarOnScroll = false
        #expect(store.rawValue(forKey: "tabbar_minimize_on_scroll") == .bool(false))
    }

    @Test func turningRotationBackOnWritesTheLegacyEnabledValue() {
        let store = InMemorySettingsStore(["landscape_mode": .string("none")])
        let model = GeneralSettingsModel(store: store)
        model.allowsRotation = true
        #expect(store.rawValue(forKey: "landscape_mode") == .string("galerie_message"))
    }

    @Test func creatingTheModelWritesNothing() {
        let store = InMemorySettingsStore()
        _ = GeneralSettingsModel(store: store)
        for key in SettingKey.allKeys { #expect(store.rawValue(forKey: key) == nil) }
    }

    @Test func rotationChangeNotifiesOnlyOnARealChange() {
        var notified = 0
        let model = GeneralSettingsModel(store: InMemorySettingsStore(), rotationChanged: { notified += 1 })
        model.allowsRotation = true
        #expect(notified == 0)
        model.allowsRotation = false
        model.allowsRotation = true
        #expect(notified == 2)
    }

    @Test func aTextSizeMigratedFromTheLegacyKeyIsShown() {
        let store = InMemorySettingsStore([SettingKey.legacyTopicTextSizeKey: .int(112)])
        _ = LegacySettingsNormalizer.run(on: store)
        #expect(GeneralSettingsModel(store: store).textSize == .percent110)
    }

    /// #1903: the slider's `text_size_percent` is gone; the model ignores it (the launch normalizer maps it first), legacy's
    /// `text_size_scale` is read (`AppSettingsView.swift:96, 394-398` @ 87fe0d1c), and an unknown scale reads as Standard.
    @Test func theRemovedPercentKeyIsIgnoredAndLegacysScaleIsRead() {
        let store = InMemorySettingsStore(["text_size_percent": .int(85), "text_size_scale": .int(110)])
        let model = GeneralSettingsModel(store: store)
        #expect(model.textSize == .percent110)
        #expect(model.textScale == TextScale(percent: 110))
        #expect(GeneralSettingsModel(store: InMemorySettingsStore(["text_size_percent": .int(70)])).textSize == .percent100)
        #expect(GeneralSettingsModel(store: InMemorySettingsStore(["text_size_scale": .int(85)])).textSize == .percent100)
    }

    /// Legacy's four choices and titles (`Common.swift:283-304` @ 87fe0d1c).
    @Test func theTextSizeChoicesAreLegacys() {
        #expect(TextSizeScale.allCases.map(\.title) == ["Standard", "+10%", "+20%", "+30%"])
        #expect(TextSizeScale.allCases.map(\.rawValue) == [100, 110, 120, 130])
    }

    /// The Réglages › Général model no longer owns the image mode: a stored value is neither read nor rewritten by it.
    @Test func theGeneralModelLeavesDisplayImagesAlone() {
        let store = InMemorySettingsStore(["display_images": .string("no")])
        let model = GeneralSettingsModel(store: store)
        model.compactMode.toggle()
        #expect(store.rawValue(forKey: "display_images") == .string("no"))
        #expect(ReaderSettings.live(store: store).autoLoadsThirdPartyImages())
    }

    @Test func privateHostsStayBlockedWhateverTheSetting() throws {
        let url = try #require(URL(string: "http://192.168.1.1/a.png"))
        let store = InMemorySettingsStore()
        for mode in ["yes", "no", "wifi"] {
            store.setRawValue(.string(mode), forKey: "display_images")
            let auto = ReaderSettings.live(store: store).autoLoadsThirdPartyImages()
            #expect(ImageDecision(origin: ImagePolicy.classify(url), autoLoadsThirdParty: auto, tapped: true) == .block)
        }
    }
}
