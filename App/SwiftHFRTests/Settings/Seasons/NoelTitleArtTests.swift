import CoreGraphics
import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1617: Noël abusé's large titles are red with snow on their letters under a coloured garland, all in the title's own row
/// (THEMES.md §4 rules 7 and 9); every other theme's title is untouched.
@MainActor
struct NoelTitleArtTests {
    /// Rule 7 for large text (≥ 3:1): the red on Noël abusé's background, and on the lightest pixel the backdrop's art can put
    /// under it (white at `artOpacity`, the stars and the ornaments reach the title's row).
    @Test func theRedKeepsThreeToOneOnTheGreenAndOverTheArt() throws {
        let background = try ReaderNoelBackdropTests.background()
        let opacity = NoelAbuseLayout.artOpacity
        let lightest = ThemeColor(
            red: background.red * (1 - opacity) + opacity, green: background.green * (1 - opacity) + opacity,
            blue: background.blue * (1 - opacity) + opacity
        )
        #expect(NoelTitleArt.red.contrast(with: background) >= 3)
        #expect(NoelTitleArt.red.contrast(with: lightest) >= 3)
        // The theme's own accent does not: that is why the titles take a lighter red.
        let accent = ThemeColor(rgb: try #require(ReaderNoelBackdropTests.noelAbuse.themeVariants).dark.accent)
        #expect(accent.contrast(with: background) < 3)
    }

    @Test func theGarlandCoversTheTextsWidthAndNoMore() {
        let piece = NoelTitleArt.garlandHeight * NoelAbuseLayout.garlandAspectRatio
        for width in [1.0, piece, piece + 1, 300, 1000] as [CGFloat] {
            let pieces = NoelTitleArt.garland(width: width)
            #expect(pieces.first?.minX == 0)
            #expect((pieces.last?.maxX ?? 0) >= width, "width \(width)")
            #expect((pieces.last?.minX ?? .infinity) < width, "a piece starts past the text, width \(width)")
            #expect(pieces.allSatisfy { $0.minY == 0 && $0.height == NoelTitleArt.garlandHeight })
            #expect(zip(pieces, pieces.dropFirst()).allSatisfy { $0.maxX == $1.minX })
        }
        for width in [0, -1, .nan, .infinity] as [CGFloat] { #expect(NoelTitleArt.garland(width: width).isEmpty) }
    }

    /// The red must be set inside `themedTitle()`, or the theme's title colour wins (the closest style to the text applies).
    @Test func theLargeTitleTakesTheArtInsideTheThemesColour() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Navigation/ScreenTitle/ScreenTitle.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        let art = try #require(text.range(of: ".noelTitleArt()"))
        let theme = try #require(text.range(of: ".themedTitle()", range: art.upperBound..<text.endIndex))
        #expect(art.upperBound <= theme.lowerBound)
    }

    private static let size = CGSize(width: 330, height: 90)

    private func render(decorations: String?) throws -> [ThemeRGB] {
        let appearance = decorations == nil ? ThemeAppearance.standard : ReaderNoelBackdropTests.noelAbuse
        let background = try ReaderNoelBackdropTests.background()
        let title = Text("Catégories").scaledFont(.largeTitle).fontWeight(.bold).noelTitleArt().themedTitle()
            .environment(\.themeAppearance, appearance)
            .environment(\.colorScheme, .dark)
        let view = ZStack(alignment: .topLeading) { Color(uiColor: background.uiColor); title }
            .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &data, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 0, to: data.count, by: 4).map {
            ThemeRGB(red: Int(data[$0]), green: Int(data[$0 + 1]), blue: Int(data[$0 + 2]))
        }
    }

    /// On the rendered pixels: the title's glyphs are the red (not the theme's cream title colour), with white snow on them, and
    /// the garland is drawn in the band above the text, inside the row.
    @Test func theRenderedTitleIsRedWithSnowUnderItsGarland() throws {
        let pixels = try render(decorations: SeasonalTheme.noelAbuseDecorations)
        let width = Int(Self.size.width * 2)
        let red = NoelTitleArt.red
        func near(_ pixel: ThemeRGB, _ colour: ThemeColor, within tolerance: Int = 12) -> Bool {
            abs(pixel.red - Int(colour.red * 255)) <= tolerance && abs(pixel.green - Int(colour.green * 255)) <= tolerance
                && abs(pixel.blue - Int(colour.blue * 255)) <= tolerance
        }
        let band = Int(NoelTitleArt.garlandHeight * 2)
        let text = pixels[(band * width)...]
        #expect(text.filter { near($0, red) }.count > 200, "no red glyph")
        #expect(text.filter { $0.red > 240 && $0.green > 240 && $0.blue > 240 }.count > 20, "no snow on the letters")
        let cream = ThemeColor(rgb: try #require(ReaderNoelBackdropTests.noelAbuse.themeVariants).dark.title)
        #expect(text.filter { near($0, cream, within: 4) && $0.blue < 0xF4 }.count < 20, "the theme's title colour still shows")
        let background = try ReaderNoelBackdropTests.background()
        let garland = pixels[..<(band * width)].filter { !near($0, background, within: 30) }
        #expect(garland.count > 50, "no garland above the title")
        // Any other theme: no red, nothing above the text.
        let plain = try render(decorations: nil)
        #expect(plain.filter { near($0, red) }.isEmpty)
    }
}
