import CoreGraphics
import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The Samain themes as the engine draws them (LOT-191, THEMES.md §2, §3, §4 rules 6–7): two theme files of the « Samain » family,
/// their art behind the content, and the witch of the packing.
@MainActor
struct SamainDecorationTests {
    private func theme(_ seasonal: SeasonalTheme) throws -> ThemeDefinition {
        try #require(ThemeCatalog.bundled.themes.first { $0.id == seasonal.rawValue })
    }

    // MARK: Theme files

    @Test func theFilesAreBundledInTheSamainFamilyAndNeverInTheGallery() throws {
        let soft = try theme(.spooktoberSoft)
        #expect(soft.name == "Spooktober soft" && soft.family == "Samain" && soft.fontDesign == .default)
        #expect(soft.decorations == SamainLayout.Kind.soft.rawValue)
        guard case .lightDark? = soft.variants else {
            Issue.record("Spooktober soft has a light and a dark variant")
            return
        }
        let abuse = try theme(.spooktoberAbuse)
        #expect(abuse.name == "Spooktober abusé" && abuse.family == "Samain" && abuse.fontDesign == .rounded)
        #expect(abuse.decorations == SamainLayout.Kind.full.rawValue)
        guard case .single? = abuse.variants else {
            Issue.record("Spooktober abusé is « clair = sombre »")
            return
        }
        #expect(!ThemeCatalog.bundled.galleryFamilies.contains { $0.family == "Samain" })
    }

    /// Over Legacy or a gallery theme the tokens, the font and the art of the Spooktober theme replace the user's, which stays
    /// stored; the soft one follows the Clair / Sombre picker, the abusé one is dark whatever it says.
    @Test(arguments: [SeasonalTheme.spooktoberSoft, .spooktoberAbuse])
    func theirTokensFontAndArtReplaceTheUsersTheme(seasonal: SeasonalTheme) throws {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        model.mode = .light
        let stored = store.value(for: SettingKey.themeID)
        let drawn = model.appearance(drawing: seasonal)
        let definition = try theme(seasonal)
        #expect(drawn.themeVariants == definition.variants)
        #expect(drawn.themeDecorations == definition.decorations)
        #expect(drawn.themeFontDesign == definition.fontDesign)
        #expect(store.value(for: SettingKey.themeID) == stored)
        #expect(model.appearance(drawing: nil) == model.appearance)
        let scheme = model.colorScheme(drawing: drawn)
        #expect(scheme == (seasonal == .spooktoberAbuse ? .dark : .light))
    }

    /// A build without the file draws the user's theme unchanged rather than a half theme.
    @Test func withoutItsFileTheUsersThemeIsDrawn() throws {
        let catalog = try ThemeFixtures.catalog()
        let model = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: catalog)
        for seasonal in [SeasonalTheme.spooktoberSoft, .spooktoberAbuse] {
            #expect(model.appearance.applying(seasonal, catalog: catalog) == model.appearance)
        }
    }

    // MARK: Art

    @Test(arguments: SamainLayout.Art.allCases)
    func everyPieceOfArtHasItsTransparentImage(art: SamainLayout.Art) throws {
        let image = try #require(UIImage(named: art.rawValue))
        #expect(abs(image.size.width / image.size.height - art.aspectRatio) < 0.02)
        let alpha = image.cgImage?.alphaInfo
        #expect(alpha != CGImageAlphaInfo.none && alpha != .noneSkipLast && alpha != .noneSkipFirst)
    }

    /// Every image of Samain's art: the backdrop's, the crossings' and the packing witch's (a literal list so the argument of the
    /// test below needs no actor; `everyListedImageIsAnAssetOfTheArt` ties it to the types).
    nonisolated private static let everyImage = [
        "SamainWeb", "SamainCandelabra", "SamainBat", "SamainMoon", "SamainPumpkin", "SamainPumpkinPlain",
        "SamainWitch", "SamainGhost", "SamainVampire", "SamainLightning", "SamainWitchSweep"
    ]

    @Test func everyListedImageIsAnAssetOfTheArt() {
        let typed = Set(SamainLayout.Art.allCases.map(\.rawValue) + NoelCrossingItem.allCases.filter(\.isSamain).map(\.assetName))
        #expect(typed.union(["SamainWitchSweep"]) == Set(Self.everyImage))
    }

    /// `name` drawn by SwiftUI at 3x on `background`, in a square of `side` points, as raw RGBA pixels, `rim` applied or not.
    private func render(_ name: String, on background: Color, rim: Bool) throws -> [UInt8] {
        let side: CGFloat = 100
        let art = Image(name).resizable().scaledToFit().frame(width: 60, height: 60)
        let content = ZStack {
            background
            if rim { art.samainRim(.dark) } else { art }
        }
        .frame(width: side, height: side)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        let width = image.width
        var pixels = [UInt8](repeating: 0, count: width * image.height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: image.height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))
        return pixels
    }

    /// WCAG 1.4.11 (the lot's acceptance criterion, rule 7), measured on what renders: every Samain image, drawn with its rim by
    /// SwiftUI at 3x over the soft theme's dark background, has a halo whose pixels next to the art (rings 2 to 4 device pixels
    /// out, up to 1.33 pt) read ≥ 3:1 against the background on average. The art's own pixels are found by drawing it on black
    /// and on white (they differ by less than half where it is mostly opaque; the soft fringe is not art). A single 1.5 pt Gaussian
    /// shadow is ≥ 3:1 on one device pixel only, and fails this.
    @Test(arguments: SamainDecorationTests.everyImage)
    func theRenderedRimKeepsEveryImagesSilhouetteThreeToOneOnTheDarkBackground(name: String) throws {
        let background = try #require(try theme(.spooktoberSoft).variants?.dark.background)
        let backdrop = Color(red: Double(background.red) / 255, green: Double(background.green) / 255, blue: Double(background.blue) / 255)
        let onBlack = try render(name, on: .black, rim: false)
        let onWhite = try render(name, on: .white, rim: false)
        let rimmed = try render(name, on: backdrop, rim: true)
        var haloContrast: [Int: [Double]] = [:]
        let width = 300
        let height = onBlack.count / 4 / width
        // A pixel's two renders differ by what shows through it: less than half of the range where it is mostly opaque.
        func isArt(_ index: Int) -> Bool { abs(Int(onBlack[index * 4]) - Int(onWhite[index * 4])) < 128 }
        var ring = [Int?](repeating: nil, count: width * height)
        var frontier: [Int] = []
        for index in 0..<(width * height) where isArt(index) {
            ring[index] = 0
            frontier.append(index)
        }
        try #require(!frontier.isEmpty)
        for distance in 1...4 {
            var next: [Int] = []
            for index in frontier {
                let column = index % width
                for step in [-width - 1, -width, -width + 1, -1, 1, width - 1, width, width + 1] {
                    let neighbour = index + step
                    let wraps = abs(neighbour % width - column) > 1
                    guard neighbour >= 0, neighbour < width * height, !wraps, ring[neighbour] == nil else { continue }
                    ring[neighbour] = distance
                    next.append(neighbour)
                }
            }
            for index in next {
                // The halo's pixel as drawn, un-premultiplied: the render is opaque (it has a background), so as is.
                let pixel = ThemeRGB(red: Int(rimmed[index * 4]), green: Int(rimmed[index * 4 + 1]), blue: Int(rimmed[index * 4 + 2]))
                haloContrast[distance, default: []].append(pixel.contrast(with: background))
            }
            frontier = next
        }
        // Ring 1 is the art's own soft fringe (partly transparent pixels over the halo): the halo is read from ring 2 on.
        for distance in 2...4 {
            let values = haloContrast[distance] ?? []
            let mean = values.reduce(0, +) / Double(max(values.count, 1))
            #expect(mean >= 3, "\(name): ring \(distance) averages \(mean):1 on \(background)")
        }
    }

    /// The rim exists on a dark scheme only (the light one draws the art plainly: `samainRim(.light)` adds no shadow colour).
    @Test func theRimIsAWhiteHaloOnTheDarkSchemeOnly() {
        #expect(SamainRim.opacity >= 0.5 && SamainRim.outline >= 1)
    }

    /// The soft bat is drawn in the operator's colour for the scheme: ≥ 3:1 on the dark background (7.13:1 in the draft) and on
    /// the light one.
    @Test func theSoftBatIsDrawnInTheDraftsColourOnBothVariants() throws {
        let variants = try #require(try theme(.spooktoberSoft).variants)
        let light = variants.light
        let dark = variants.dark
        #expect(SamainLayout.batOnDark.contrast(with: dark.background) >= 7)
        #expect(SamainLayout.batOnLight.contrast(with: light.background) >= 3)
        #expect(SamainLayout.Kind.soft.opacity == 1)
    }

    /// The abusé art is drawn at `fullOpacity`: even a white pixel there keeps the text native screens draw on the background
    /// ≥ 4.5:1: the system label and its secondary label (60 % of #EBEBF5, the section headers) of the dark appearance the
    /// theme imposes, and the tint.
    @Test func theAbuseArtKeepsTheTextOnTheBackgroundReadable() throws {
        guard case let .single(tokens)? = try theme(.spooktoberAbuse).variants else {
            Issue.record("Spooktober abusé is single-variant")
            return
        }
        let white = ThemeRGB(red: 255, green: 255, blue: 255)
        let underArt = tokens.background.mixed(with: white, amount: SamainLayout.Kind.full.opacity)
        let secondaryLabel = underArt.mixed(with: ThemeRGB(red: 235, green: 235, blue: 245), amount: 0.6)
        for text in [white, secondaryLabel, tokens.accentText] {
            #expect(underArt.contrast(with: text) >= 4.5, "\(text)")
        }
    }

    // MARK: Layout

    /// A screen and its insets.
    private struct Screen {
        var size: CGSize
        var top: CGFloat
        var bottom: CGFloat
    }

    private static let screens = [
        Screen(size: CGSize(width: 402, height: 874), top: 59, bottom: 34),
        Screen(size: CGSize(width: 1024, height: 1366), top: 24, bottom: 20),
        Screen(size: CGSize(width: 375, height: 667), top: 20, bottom: 0),
        Screen(size: CGSize(width: 320, height: 568), top: 20, bottom: 0),
        Screen(size: CGSize(width: 260, height: 700), top: 24, bottom: 0)
    ]

    @Test(arguments: [SamainLayout.Kind.soft, .full])
    func everyPieceStaysOnTheScreen(kind: SamainLayout.Kind) {
        for device in Self.screens {
            let screen = CGRect(origin: .zero, size: device.size)
            let pieces = SamainLayout.pieces(kind, in: device.size, topInset: device.top, bottomInset: device.bottom)
            #expect(!pieces.isEmpty, "\(device.size)")
            for piece in pieces { #expect(screen.contains(piece.frame), "\(piece.art) \(device.size)") }
        }
    }

    /// Rule 9: nothing of either theme starts behind the status bar.
    @Test(arguments: [SamainLayout.Kind.soft, .full])
    func noPieceStartsBehindTheStatusBar(kind: SamainLayout.Kind) {
        for device in Self.screens {
            let pieces = SamainLayout.pieces(kind, in: device.size, topInset: device.top, bottomInset: device.bottom)
            #expect(pieces.allSatisfy { $0.frame.minY >= device.top }, "\(kind) \(device.size)")
        }
    }

    @Test func theAbuseThemeHasMoreArtAndItsPumpkinsStandOnTheHomeIndicatorInset() throws {
        let size = CGSize(width: 402, height: 874)
        let pieces = SamainLayout.pieces(.full, in: size, topInset: 59, bottomInset: 34)
        let soft = SamainLayout.pieces(.soft, in: size, topInset: 59, bottomInset: 34)
        #expect(pieces.count > soft.count)
        #expect(Set(pieces.map(\.art)) == Set(SamainLayout.Art.allCases))
        for piece in pieces where [.pumpkin, .pumpkinPlain, .candelabra].contains(piece.art) {
            #expect(piece.frame.maxY == size.height - 34)
        }
        let candelabra = try #require(pieces.first { $0.art == .candelabra })
        #expect(!pieces.filter { $0.art == .pumpkin || $0.art == .pumpkinPlain }.contains { $0.frame.intersects(candelabra.frame) })
    }

    @Test func aNarrowOrShortColumnHasNoArt() {
        for kind in [SamainLayout.Kind.soft, .full] {
            #expect(SamainLayout.pieces(kind, in: CGSize(width: 200, height: 800), topInset: 20, bottomInset: 0).isEmpty)
            #expect(SamainLayout.pieces(kind, in: CGSize(width: 400, height: 300), topInset: 20, bottomInset: 0).isEmpty)
            #expect(SamainLayout.pieces(kind, in: .zero, topInset: 0, bottomInset: 0).isEmpty)
        }
    }

    // MARK: The witch of the packing

    @Test func theWitchEntersAndLeavesOutsideTheBandAndStandsInIt() throws {
        let area = CGSize(width: 402, height: 650)
        let start = try #require(SamainSweepLayout.frame(in: area, windowHeight: 874, progress: 0))
        let end = try #require(SamainSweepLayout.frame(in: area, windowHeight: 874, progress: 1))
        #expect(start.maxX <= 0 && end.minX >= area.width - 1e-9)
        for step in 0...20 {
            let frame = try #require(SamainSweepLayout.frame(in: area, windowHeight: 874, progress: Double(step) / 20))
            #expect(frame.minY >= 0 && frame.maxY <= area.height)
            #expect(frame.height <= SamainSweepLayout.maxHeight)
            #expect(abs(frame.width / frame.height - SamainSweepLayout.aspectRatio) < 1e-9)
        }
        // She walks from the leading edge to the trailing one.
        let middle = try #require(SamainSweepLayout.frame(in: area, windowHeight: 874, progress: 0.5))
        #expect(start.minX < middle.minX && middle.minX < end.minX)
    }

    @Test func theWitchIsAQuarterOfTheWindowAndNeverTallerThanTheBand() {
        #expect(SamainSweepLayout.height(window: 874, band: 650) == 218.5)
        #expect(SamainSweepLayout.height(window: 2000, band: 650) == SamainSweepLayout.maxHeight)
        #expect(SamainSweepLayout.height(window: 874, band: 100) == 100)
        #expect(SamainSweepLayout.frame(in: .zero, windowHeight: 874, progress: 0.5) == nil)
        #expect(SamainSweepLayout.frame(in: CGSize(width: 402, height: 650), windowHeight: 0, progress: 0.5) == nil)
        // A progress outside 0...1 (a late frame, a NaN) never moves her out of range.
        let area = CGSize(width: 402, height: 650)
        func frame(_ progress: Double) -> CGRect? { SamainSweepLayout.frame(in: area, windowHeight: 874, progress: progress) }
        #expect(frame(3) == frame(1))
        #expect(frame(.nan) == frame(0))
    }

    @Test func theWitchImageIsBundledWithTheLayoutsRatio() throws {
        let image = try #require(UIImage(named: "SamainWitchSweep"))
        #expect(abs(image.size.width / image.size.height - SamainSweepLayout.aspectRatio) < 0.02)
    }

    // MARK: Packing overlay

    /// Samain's packing is the witch, never Noël's elves; Noël's (and no theme at all) stays the elves.
    @Test(arguments: [
        (SeasonalTheme.spooktoberSoft, PackingOverlay.witch), (.spooktoberAbuse, .witch),
        (.noelSoft, .elves), (.noelAbuse, .elves)
    ])
    func samainPackingIsTheWitchAndNoelsTheElves(theme: SeasonalTheme, overlay: PackingOverlay) {
        #expect(PackingOverlay(theme: theme) == overlay)
        #expect(PackingOverlay(theme: nil) == .elves)
    }
}

// MARK: Soft art placement (#1469)

extension SamainDecorationTests {
    /// The board (`theme-samain.jpg`): the web hangs in the top trailing corner, the candelabra and the small bat stand in the
    /// large title's row. The web starts just under the status bar (its time and icons are never under art, rule 9) and ends above
    /// the first content row (final review of #1441); the pair keeps to the trailing half of the title row, left of the web.
    @Test func theSoftArtIsPlacedAsOnTheBoardClearOfTheStatusBarAndTheRows() throws {
        for device in Self.screens where device.size.width >= SamainLayout.titleArtMinimumWidth {
            let pieces = SamainLayout.pieces(.soft, in: device.size, topInset: device.top, bottomInset: device.bottom)
            #expect(pieces.map(\.art) == [.web, .candelabra, .bat], "\(device.size)")
            let web = try #require(pieces.first)
            #expect(web.mirrored && web.frame.maxX == device.size.width && web.frame.minY == device.top, "\(device.size)")
            #expect(web.frame.maxY <= device.top + SamainLayout.titleRows, "\(device.size)")
            let row = CGRect(
                x: 0, y: device.top + SamainLayout.navigationRow, width: device.size.width, height: SamainLayout.largeTitleRow
            )
            for piece in pieces.dropFirst() {
                #expect(row.contains(piece.frame), "\(piece.art) \(device.size)")
                #expect(piece.frame.minX >= device.size.width / 2 && piece.frame.maxX <= web.frame.minX, "\(piece.art) \(device.size)")
            }
            #expect(!pieces[1].frame.intersects(pieces[2].frame))
            // The web hangs in the trailing corner only; a leading column of title text is never under it.
            #expect(web.frame.width <= device.size.width * 0.2 + 1e-9)
        }
    }

    /// A column too narrow for a title and the pair beside it, or a screen with no status bar inset (its navigation bar is one
    /// row, the pair would sit behind the button), keeps the web alone.
    @Test(arguments: [CGSize(width: 320, height: 568), CGSize(width: 466, height: 678)])
    func aNarrowOrBarlessScreenHasTheWebAlone(size: CGSize) {
        let pieces = SamainLayout.pieces(.soft, in: size, topInset: size.width < 360 ? 20 : 0, bottomInset: 0)
        #expect(pieces.map(\.art) == [.web])
    }

    /// The lightest and the darkest opaque pixel of the web's art, as greys of their luma (measured on the asset, so a redrawn web
    /// is held to the same test).
    private func webExtremes() throws -> (lightest: ThemeRGB, darkest: ThemeRGB) {
        let cgImage = try #require(UIImage(named: SamainLayout.Art.web.rawValue)?.cgImage)
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var lumas: [Double] = []
        for index in stride(from: 0, to: pixels.count, by: 4) where pixels[index + 3] >= 128 {
            let alpha = Double(pixels[index + 3]) / 255
            let red = Double(pixels[index]) / 255 / alpha
            let green = Double(pixels[index + 1]) / 255 / alpha
            let blue = Double(pixels[index + 2]) / 255 / alpha
            lumas.append(min(1, 0.299 * red + 0.587 * green + 0.114 * blue))
        }
        let low = try #require(lumas.min())
        let high = try #require(lumas.max())
        func grey(_ luma: Double) -> ThemeRGB {
            let level = Int((luma * 255).rounded())
            return ThemeRGB(red: level, green: level, blue: level)
        }
        return (grey(high), grey(low))
    }

    /// The one exception to rule 9: the web's strands pass behind the navigation bar's trailing button, drawn at
    /// `SamainLayout.webOpacity`. Even the web's lightest pixel (and its rim) there keeps the button's glyph (the tint) at 3:1
    /// (WCAG 1.4.11) and a label at 4.5:1 on the dark variant; its darkest pixel does the same on the light one.
    @Test func theWebFadedBehindTheNavigationButtonKeepsItsGlyphReadable() throws {
        let variants = try #require(try theme(.spooktoberSoft).variants)
        let art = try webExtremes()
        let darkUnder = variants.dark.background.mixed(with: art.lightest, amount: SamainLayout.webOpacity)
        #expect(darkUnder.contrast(with: variants.dark.accentText) >= 3)
        #expect(darkUnder.contrast(with: ThemeRGB(red: 255, green: 255, blue: 255)) >= 4.5)
        let lightUnder = variants.light.background.mixed(with: art.darkest, amount: SamainLayout.webOpacity)
        #expect(lightUnder.contrast(with: variants.light.accentText) >= 3)
        #expect(lightUnder.contrast(with: ThemeRGB(red: 0, green: 0, blue: 0)) >= 4.5)
        let pieces = SamainLayout.pieces(.soft, in: CGSize(width: 402, height: 874), topInset: 59, bottomInset: 34)
        #expect(pieces.map(\.opacity) == [SamainLayout.webOpacity, 1, 1])
    }
}
