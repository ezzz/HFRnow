import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// The sources sit next to the tests in the checkout CI builds from; the tests that read them are off when they run without it.
/// Not main-actor isolated: a test trait's closure is `Sendable`.
private enum IconSources {
    static let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "SwiftHFR")
    static let exist = FileManager.default.fileExists(atPath: app.appending(path: "Settings").path)
}

@MainActor @Suite(.timeLimit(.minutes(5)))
struct AppIconPackTests {
    private let calendar = IconTestCalendar.calendar

    private struct Expected {
        let raw: String
        let name: String
        let pack: AppIconPack
        let dated: Bool

        init(_ raw: String, _ name: String, _ pack: AppIconPack, _ dated: Bool) {
            self.raw = raw
            self.name = name
            self.pack = pack
            self.dated = dated
        }
    }

    private func model(
        _ store: InMemorySettingsStore = InMemorySettingsStore(), current: String? = nil, on date: Date
    ) -> AppIconSettingsModel {
        AppIconSettingsModel(store: store, switcher: FakeIconSwitcher(current: current), calendar: calendar, now: { date })
    }

    private func offered(on date: Date) -> Set<AppIconOption> {
        Set(model(on: date).sections.flatMap(\.options))
    }

    // MARK: Packs

    @Test(arguments: [
        "superblue", "redface3dbig", "redface", "redface-blue", "blue", "white", "classic", "classic-red", "beta"
    ])
    func aShippedOptionKeepsItsRawValueNameAndPack(raw: String) {
        let names = [
            "superblue": "", "redface3dbig": "Icon-RedFace3DBig", "redface": "Icon-REDFACE", "redface-blue": "Icon-REDFACEBLUE",
            "blue": "Icon-BLUE", "white": "Icon-WHITE", "classic": "Icon-CLASSIC", "classic-red": "Icon-CLASSIC-RED", "beta": "Icon-BETA"
        ]
        let option = AppIconOption(rawValue: raw)
        #expect(option?.alternateIconName ?? "" == names[raw])
        #expect(option?.pack == (raw == "beta" ? .beta : .legacy))
        #expect(option?.window == nil)
    }

    @Test func everyAlternateIconNameIsInTheBuiltInfoPlist() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let alternates = Set((icons?["CFBundleAlternateIcons"] as? [String: Any])?.keys.map { $0 } ?? [])
        for option in AppIconOption.allCases {
            guard let name = option.alternateIconName else { continue }
            #expect(alternates.contains(name), "\(name) is missing from ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES")
        }
    }

    @Test func theNoelIconsAreInTheSeasonPackWithTheirNames() {
        #expect(AppIconOption.noelRedface.rawValue == "noel-redface")
        #expect(AppIconOption.noelRedface.alternateIconName == "Icon-NOEL-REDFACE")
        #expect(AppIconOption.noelHfr.rawValue == "noel-hfr")
        #expect(AppIconOption.noelHfr.alternateIconName == "Icon-NOEL-HFR")
        #expect(AppIconOption.noelRedface.pack == .season)
        #expect(AppIconOption.noelHfr.pack == .season)
    }

    @Test func theLot190IconsHaveTheirRawValueNamePackAndWindow() {
        let expected: [Expected] = [
            Expected("classic-blue", "Icon-CLASSIC-BLUE", .legacy, false),
            Expected("orange", "Icon-ORANGE", .legacy, false),
            Expected("beta-red", "Icon-BETA-RED", .beta, false),
            Expected("xface", "Icon-XFACE", .xface, false),
            Expected("xface-pride", "Icon-XFACE-PRIDE", .xface, false),
            Expected("xface-pride-outline", "Icon-XFACE-PRIDE-OUTLINE", .xface, false),
            Expected("xface-gradient-light", "Icon-XFACE-GRADIENT-LIGHT", .xface, false),
            Expected("xface-gradient-dark", "Icon-XFACE-GRADIENT-DARK", .xface, false),
            Expected("xface-gold", "Icon-XFACE-GOLD", .xface, false),
            Expected("xface-gold-on-black", "Icon-XFACE-GOLD-ON-BLACK", .xface, false),
            Expected("xface-gold-outline", "Icon-XFACE-GOLD-OUTLINE", .xface, false),
            Expected("xface-5250", "Icon-XFACE-5250", .xface, false),
            Expected("xface-negative", "Icon-XFACE-NEGATIVE", .xface, false),
            Expected("xface-negative-inverted", "Icon-XFACE-NEGATIVE-INVERTED", .xface, false),
            Expected("xface-sunset", "Icon-XFACE-SUNSET", .xface, false),
            Expected("halloween-jack", "Icon-HALLOWEEN-JACK", .season, true),
            Expected("halloween-hfr", "Icon-HALLOWEEN-HFR", .season, true),
            Expected("spring", "Icon-SPRING", .season, false),
            Expected("summer", "Icon-SUMMER", .season, false),
            Expected("winter", "Icon-WINTER", .season, false)
        ]
        #expect(expected.count == 20)
        for row in expected {
            let option = AppIconOption(rawValue: row.raw)
            #expect(option?.alternateIconName == row.name, "\(row.raw)")
            #expect(option?.pack == row.pack, "\(row.raw)")
            #expect((option?.window != nil) == row.dated, "\(row.raw)")
        }
    }

    @Test func theLiquidGlassIconsHaveTheirRawValueNameTitlePackAndNoWindow() {
        let expected: [Expected] = [
            Expected("glass-h", "Icon-GLASS-H", .glass, false),
            Expected("glass-face-ring", "Icon-GLASS-FACE-RING", .glass, false),
            Expected("glass-face-disc", "Icon-GLASS-FACE-DISC", .glass, false)
        ]
        #expect(AppIconPack.glass.title == "Liquid Glass")
        #expect(expected.map { AppIconOption(rawValue: $0.raw)?.title } == ["H plein cadre", "Face anneau", "Face disque"])
        for row in expected {
            let option = AppIconOption(rawValue: row.raw)
            #expect(option?.alternateIconName == row.name, "\(row.raw)")
            #expect(option?.pack == row.pack, "\(row.raw)")
            #expect(option?.window == nil, "\(row.raw)")
        }
    }

    /// #1618: the glass versions of Défaut, REDFACE Blue, Beta and four X-face icons (Fierté, Dégradé clair and sombre, Or sur
    /// noir), after the three of #1409 in the pack.
    @Test func theLiquidGlassV2IconsHaveTheirRawValueNameTitlePackAndNoWindow() {
        let expected: [Expected] = [
            Expected("glass-default", "Icon-GLASS-DEFAULT", .glass, false),
            Expected("glass-redface-blue", "Icon-GLASS-REDFACE-BLUE", .glass, false),
            Expected("glass-beta", "Icon-GLASS-BETA", .glass, false),
            Expected("glass-xface-pride", "Icon-GLASS-XFACE-PRIDE", .glass, false),
            Expected("glass-xface-gradient-light", "Icon-GLASS-XFACE-GRADIENT-LIGHT", .glass, false),
            Expected("glass-xface-gradient-dark", "Icon-GLASS-XFACE-GRADIENT-DARK", .glass, false),
            Expected("glass-xface-gold-on-black", "Icon-GLASS-XFACE-GOLD-ON-BLACK", .glass, false)
        ]
        #expect(expected.map { AppIconOption(rawValue: $0.raw)?.title } == [
            "Défaut verre", "REDFACE Blue verre", "Beta verre", "Fierté verre", "Dégradé clair verre", "Dégradé sombre verre",
            "Or sur noir verre"
        ])
        for row in expected {
            let option = AppIconOption(rawValue: row.raw)
            #expect(option?.alternateIconName == row.name, "\(row.raw)")
            #expect(option?.pack == row.pack, "\(row.raw)")
            #expect(option?.window == nil, "\(row.raw)")
        }
        let glassPack = AppIconOption.allCases.filter { $0.pack == .glass }.map(\.rawValue)
        #expect(glassPack == ["glass-h", "glass-face-ring", "glass-face-disc"] + expected.map(\.raw))
    }

    @Test func halloweenIconsAreOfferedOnlyInOctober() {
        #expect(offered(on: IconTestCalendar.date(2026, 9, 30)).isDisjoint(with: [.halloweenJack, .halloweenHfr]))
        #expect(offered(on: IconTestCalendar.date(2026, 10, 1)).isSuperset(of: [.halloweenJack, .halloweenHfr]))
        #expect(offered(on: IconTestCalendar.date(2026, 10, 31)).isSuperset(of: [.halloweenJack, .halloweenHfr]))
        #expect(offered(on: IconTestCalendar.date(2026, 11, 1)).isDisjoint(with: [.halloweenJack, .halloweenHfr]))
    }

    @Test func everyAlternateIconOfTheBuildHasAnOptionWithAPack() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let alternates = Set((icons?["CFBundleAlternateIcons"] as? [String: Any])?.keys.map { $0 } ?? [])
        let optionNames = Set(AppIconOption.allCases.compactMap(\.alternateIconName))
        #expect(!alternates.isEmpty)
        let extra = alternates.subtracting(optionNames)
        let missing = optionNames.subtracting(alternates)
        #expect(alternates == optionNames, "unregistered: \(extra), unbuilt: \(missing)")
    }

    @Test(.enabled(if: IconSources.exist)) func everyOptionHasItsIconBundleInTheSources() {
        for option in AppIconOption.allCases {
            let manifest = IconSources.app.appending(path: "\(option.iconBundleName).icon").appending(path: "icon.json")
            #expect(FileManager.default.fileExists(atPath: manifest.path), "no \(option.iconBundleName).icon")
        }
    }

    /// #874: the black rim is the real icon, so no appearance of REDFACE 3D Big may bring the red background fill back.
    @Test(.enabled(if: IconSources.exist)) func redface3DBigBackgroundIsNearBlackInEveryAppearance() throws {
        let url = IconSources.app.appending(path: "Icon-RedFace3DBig.icon").appending(path: "icon.json")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let specializations = try #require(json["fill-specializations"] as? [[String: Any]])
        #expect(Set(specializations.compactMap { $0["appearance"] as? String }) == ["dark", "tinted"])
        #expect(specializations.count == 3, "default, dark and tinted")
        for specialization in specializations {
            let fill = try #require(specialization["value"] as? [String: Any])
            let color = try #require(fill["automatic-gradient"] as? String ?? fill["solid"] as? String)
            let components = color.drop { $0 != ":" }.dropFirst().split(separator: ",").compactMap { Double($0) }
            #expect(components.count == 4)
            #expect(components.prefix(3).allSatisfy { $0 < 0.1 }, "\(color) is not near-black")
        }
    }

    @Test func sectionsFollowThePackOrderAndOmitEmptyPacks() {
        let packs = model(on: IconTestCalendar.date(2026, 12, 10)).sections.map(\.pack)
        #expect(packs == [.legacy, .beta, .xface, .season, .glass])
        #expect(model(on: IconTestCalendar.date(2026, 6, 10)).sections.map(\.pack) == [.legacy, .beta, .xface, .season, .glass])
    }

    @Test func everyOptionBelongsToExactlyOneSectionWhenItsWindowIsOpen() {
        let sections = model(on: IconTestCalendar.date(2026, 12, 10)).sections
        let day = IconTestCalendar.date(2026, 12, 10)
        let closed = AppIconOption.allCases.filter { !$0.isOffered(on: day, calendar: calendar) }
        #expect(sections.flatMap(\.options).count == AppIconOption.allCases.count - closed.count)
        #expect(Set(sections.flatMap(\.options)).count == sections.flatMap(\.options).count)
    }

    // MARK: Windows (Noël, 01/12 to 26/12 inclusive)

    @Test(arguments: [
        (2026, 11, 30, false), (2026, 12, 1, true), (2026, 12, 15, true), (2026, 12, 26, true), (2026, 12, 27, false), (2027, 1, 5, false)
    ])
    func theNoelIconsAreOfferedOnlyInsideTheirWindow(year: Int, month: Int, day: Int, shown: Bool) {
        let options = offered(on: IconTestCalendar.date(year, month, day))
        #expect(options.contains(.noelRedface) == shown)
        #expect(options.contains(.noelHfr) == shown)
    }

    @Test func theLastSecondsOfThe26thAreStillInsideTheWindow() {
        #expect(AppIconOption.noelHfr.window?.contains(IconTestCalendar.date(2026, 12, 26, hour: 23), calendar: calendar) == true)
        #expect(AppIconOption.noelHfr.window?.contains(IconTestCalendar.date(2026, 12, 27, hour: 0), calendar: calendar) == false)
    }

    @Test func aWindowThatWrapsTheYearCoversBothEnds() {
        let window = IconWindow(startMonth: 12, startDay: 20, endMonth: 1, endDay: 5)
        #expect(window.contains(IconTestCalendar.date(2026, 12, 25), calendar: calendar))
        #expect(window.contains(IconTestCalendar.date(2027, 1, 5), calendar: calendar))
        #expect(!window.contains(IconTestCalendar.date(2027, 1, 6), calendar: calendar))
        #expect(!window.contains(IconTestCalendar.date(2026, 12, 19), calendar: calendar))
    }

    @Test func aDatedIconOutsideItsWindowCannotBeChosen() async {
        let switcher = FakeIconSwitcher()
        let model = AppIconSettingsModel(
            store: InMemorySettingsStore(), switcher: switcher, calendar: calendar, now: { IconTestCalendar.date(2026, 11, 30) }
        )
        await model.select(.noelHfr)
        #expect(switcher.applied.isEmpty)
        #expect(model.selection == .superblue)
    }

    @Test func aDatedIconInsideItsWindowCanBeChosen() async {
        let switcher = FakeIconSwitcher()
        let store = InMemorySettingsStore()
        let model = AppIconSettingsModel(store: store, switcher: switcher, calendar: calendar, now: { IconTestCalendar.date(2026, 12, 1) })
        await model.select(.noelHfr)
        #expect(switcher.applied == ["Icon-NOEL-HFR"])
        #expect(store.rawValue(forKey: "icon") == .string("noel-hfr"))
    }

    @Test func theActiveDatedIconStaysListedAfterItsWindowSoTheRingShowsWhereTheUserIs() {
        let model = model(current: "Icon-NOEL-HFR", on: IconTestCalendar.date(2027, 1, 3))
        #expect(model.selection == .noelHfr)
        let options = model.sections.flatMap(\.options)
        #expect(options.contains(.noelHfr))
        #expect(!options.contains(.noelRedface))
    }

    // MARK: Previous icon

    @Test func choosingADatedIconRemembersTheIconItReplacesOnlyOnce() async {
        let store = InMemorySettingsStore()
        let model = AppIconSettingsModel(
            store: store, switcher: FakeIconSwitcher(current: "Icon-BLUE"), calendar: calendar, now: { IconTestCalendar.date(2026, 12, 2) }
        )
        await model.select(.noelRedface)
        #expect(store.rawValue(forKey: "icon_previous") == .string("blue"))
        await model.select(.noelHfr)
        #expect(store.rawValue(forKey: "icon_previous") == .string("blue"))
        await model.select(.white)
        #expect(store.rawValue(forKey: "icon_previous") == nil)
    }

    // MARK: Previews

    @Test func everyOptionHasAPreviewImageInTheAppCatalogue() {
        for option in AppIconOption.allCases {
            #expect(UIImage(named: option.previewImageName) != nil, "no preview image \(option.previewImageName)")
        }
    }

    @Test func thePreviewNameFollowsTheIconBundleName() {
        #expect(AppIconOption.superblue.previewImageName == "IconPreview-Icon-RedFace3D")
        #expect(AppIconOption.noelHfr.previewImageName == "IconPreview-Icon-NOEL-HFR")
        #expect(AppIconOption.classicRed.previewImageName == "IconPreview-Icon-CLASSIC-RED")
    }

    // MARK: Grid layout

    @Test(arguments: [(393.0, 4), (390.0, 4), (402.0, 4), (430.0, 5), (375.0, 4), (320.0, 3), (820.0, 10)])
    func theGridFitsFourColumnsOnA61InchPhone(width: Double, columns: Int) {
        #expect(AppIconGridLayout.columnCount(screenWidth: CGFloat(width)) == columns)
    }

    @Test func aThumbnailIsTheHomeScreenSizeAndTheCellKeepsA44ptTarget() {
        #expect(AppIconGridLayout.iconSide == 60)
        #expect(AppIconGridLayout.minimumCell >= 44)
        // The cell is the thumbnail plus its 4 pt padding on each side (the selection ring).
        #expect(AppIconGridLayout.iconSide + 8 <= AppIconGridLayout.minimumCell)
    }
}
