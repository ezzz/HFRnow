import CoreGraphics
import Foundation
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Noël soft's snowy fir and its red gift (#1616, #1625, #1652; THEMES.md §2, §4 rules 7 and 9): three body lines tall, standing on
/// the bottom bars of the screen on show, just left of the reader's reply button or over a list's trailing tab, covering no
/// control, and see-through enough for the text that scrolls under it to keep 4.5:1.
@MainActor
struct NoelFirTests {
    /// The default body line: 17 pt at Dynamic Type Large and the app's 100 % (20.29 pt on iOS 27.2).
    private static var defaultLine: CGFloat { NoelFirLayout.bodyLine(scale: .standard, size: .large) }
    private static let phone = CGSize(width: 402, height: 874)

    private func layout(_ anchor: NoelFirAnchor, window: CGSize = phone, line: CGFloat = defaultLine) throws -> NoelFirLayout {
        try #require(NoelFirLayout(anchor: anchor, window: window, line: line, defaultLine: Self.defaultLine))
    }

    /// #1652 (operator, O1): three body lines at the text size in use, at most four lines of the default size; the gift at the
    /// fir's foot, smaller than a line; fir, gift and snow standing on the bars' top edge, the fir ending at the anchor.
    @Test(arguments: [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility2, .accessibility5])
    func theFirIsThreeBodyLinesTallAndAtMostFourDefaultLines(size: DynamicTypeSize) throws {
        let line = NoelFirLayout.bodyLine(scale: .standard, size: size)
        let result = try layout(NoelFirAnchor(barsTop: 791, trailing: 369), line: line)
        #expect(abs(result.fir.height - min(3 * line, 4 * Self.defaultLine)) < 0.001)
        if size == .large { #expect(abs(result.fir.height - 3 * Self.defaultLine) < 0.001) }
        if size >= .accessibility2 { #expect(abs(result.fir.height - 4 * Self.defaultLine) < 0.001, "capped at four lines") }
        #expect(result.gift.height < line)
        #expect(result.gift.maxY == result.fir.maxY && result.snow.maxY == result.fir.maxY)
        #expect(result.fir.maxY == 791 - NoelFirLayout.barGap)
        #expect(result.fir.maxX == 369)
        #expect(result.gift.minX < result.fir.minX + result.fir.width / 2, "the gift stands on the fir's leading side")
    }

    /// The app's « Taille du texte » scales the fir with the text (LOT-169).
    @Test func theFirFollowsTheAppsTextSize() throws {
        let line = NoelFirLayout.bodyLine(scale: TextScale(percent: 130), size: .large)
        #expect(line > Self.defaultLine * 1.25)
        let result = try layout(NoelFirAnchor(barsTop: 791, trailing: 369), line: line)
        #expect(abs(result.fir.height - 3 * line) < 0.001)
    }

    /// No room above the anchor, or a size that is not one: no fir.
    @Test func withoutRoomThereIsNoFir() {
        func fir(_ barsTop: CGFloat, _ trailing: CGFloat, window: CGSize = Self.phone, line: CGFloat = 20) -> NoelFirLayout? {
            NoelFirLayout(anchor: NoelFirAnchor(barsTop: barsTop, trailing: trailing), window: window, line: line, defaultLine: 20)
        }
        #expect(fir(791, 369) != nil)
        #expect(fir(40, 369) == nil)
        #expect(fir(791, 20) == nil)
        #expect(fir(.nan, 369) == nil)
        #expect(fir(791, 369, window: .zero) == nil)
        #expect(fir(791, 369, line: 0) == nil)
    }

    /// The tiers are in the unit square, narrower going up, and each snow cap lies inside its own tier's triangle.
    @Test func theTiersAndTheirSnowStayInsideTheUnitSquareAndTheirTriangle() {
        let tiers = NoelFirLayout.tiers
        #expect(tiers.count == 3)
        #expect(tiers.map(\.halfWidth) == tiers.map(\.halfWidth).sorted())
        for tier in tiers {
            #expect(tier.apexY >= 0 && tier.baseY <= 1 && tier.halfWidth <= 0.5)
            for point in tier.snow {
                #expect(point.y >= tier.apexY - 0.0001 && point.y <= tier.baseY)
                #expect(abs(point.x - 0.5) <= tier.halfWidth(at: point.y) + 0.0001, "\(point)")
            }
        }
        let trunk = NoelFirLayout.trunk
        #expect(trunk.minX >= 0 && trunk.maxX <= 1 && trunk.minY >= 0 && trunk.maxY <= 1)
        #expect(trunk.maxY > (NoelFirLayout.tiers.map(\.baseY).max() ?? 1))
    }

    @Test func theGiftImageIsTheNoelGiftArt() throws {
        let image = try #require(UIImage(named: "NoelGift"))
        #expect(abs(image.size.width / image.size.height - NoelFirLayout.giftAspectRatio) < 0.01)
    }

    // MARK: The anchors

    /// The fir follows the screen on the right (the reader's column beside a list), and among screens as far right the last
    /// shown (a screen pushed over another); a screen that goes hands it back; a screen that moves keeps its rank.
    @Test func theFirFollowsTheScreenOnTheRightThenTheLastShown() {
        let anchors = NoelFirAnchors()
        let list = UUID(), reader = UUID(), pushed = UUID()
        let column = NoelFirAnchor.Screen(frame: CGRect(x: 0, y: 0, width: 380, height: 626), insets: EdgeInsets())
        let detail = NoelFirAnchor.Screen(frame: CGRect(x: 381, y: 0, width: 509, height: 626), insets: EdgeInsets())
        #expect(anchors.current == nil)
        anchors.show(list, role: .list, screen: column)
        anchors.show(reader, role: .readerRail, screen: detail)
        #expect(anchors.current == NoelFirAnchor(role: .readerRail, screen: detail))
        anchors.hide(reader)
        #expect(anchors.current == NoelFirAnchor(role: .list, screen: column))
        anchors.show(pushed, role: .readerBottomBar, screen: column)
        #expect(anchors.current == NoelFirAnchor(role: .readerBottomBar, screen: column), "the screen pushed over the list")
        var taller = column
        taller.insets.bottom = 40
        anchors.move(list, role: .list, screen: taller)
        #expect(anchors.current == NoelFirAnchor(role: .readerBottomBar, screen: column), "a move keeps the list under the pushed one")
        anchors.hide(pushed)
        #expect(anchors.current == NoelFirAnchor(role: .list, screen: taller))
        anchors.hide(list)
        #expect(anchors.current == nil)
        // A split's hidden sidebar is laid out off the window (measured at x -220): never the fir's screen.
        anchors.show(UUID(), role: .list, screen: NoelFirAnchor.Screen(frame: CGRect(x: -220, y: 0, width: 220, height: 626),
                                                                       insets: EdgeInsets()))
        #expect(anchors.current == nil)
    }

    /// The bars' top is the bottom of the screen's safe-area frame (what its geometry reader gives, measured: the iPhone list's
    /// frame ends at 791, the tab bar's top); the trailing edge, its trailing edge less the role's inset.
    @Test func anAnchorIsReadFromTheScreensSafeAreaFrame() {
        let screen = NoelFirAnchor.Screen(
            frame: CGRect(x: 10, y: 116, width: 400, height: 675), insets: EdgeInsets(top: 116, leading: 0, bottom: 83, trailing: 0)
        )
        for role in [NoelFirAnchor.Role.list, .readerBottomBar, .readerStrip, .readerRail] {
            let anchor = NoelFirAnchor(role: role, screen: screen)
            #expect(anchor.barsTop == 791 + NoelFirAnchor.barsInset(for: role))
            #expect(anchor.trailing == 410 - NoelFirAnchor.trailingInset(for: role))
        }
        #expect(ReaderBottomBar.Placement.bottomBar.noelFirRole == .readerBottomBar)
        #expect(ReaderBottomBar.Placement.inset.noelFirRole == .readerStrip)
        #expect(ReaderBottomBar.Placement.rail.noelFirRole == .readerRail)
    }

    // MARK: Measured screens

    /// The screens measured on the iOS 27.2 simulator (`NoelFirShotTests`, #1652): the geometry the screen reports, and the
    /// controls along its bottom (bar buttons, tab buttons, the page bubble), with the reply button and the trailing tab.
    nonisolated struct Measured: Sendable, CustomTestStringConvertible {
        var name: String
        var role: NoelFirAnchor.Role
        var window: CGSize
        var screen: NoelFirAnchor.Screen
        var controls: [CGRect]
        /// The top edge of the bars' glass under the fir (tab bar platter, toolbar pills); nil without bars at the bottom.
        var glassTop: CGFloat?
        var reply: CGRect?
        var trailingTab: CGRect?
        /// Measured on an iPad simulator (its bars' margins).
        var pad = false
        var testDescription: String { name }
    }

    nonisolated static let measured: [Measured] = NoelFirMeasurements.all

    /// #1652: on every measured screen the fir stands on the bars (its foot at most 6 pt above their glass), touches no control,
    /// ends just left of the reply button (at most 8 pt from it), or stands over the list's trailing tab; inside the window.
    @Test(arguments: measured)
    func theFirStandsOnTheBarsLeftOfTheReplyButtonAndCoversNoControl(screen: Measured) throws {
        let anchor = NoelFirAnchor(role: screen.role, screen: screen.screen, pad: screen.pad)
        let result = try layout(anchor, window: screen.window)
        if let glass = screen.glassTop {
            #expect(result.bounds.maxY <= glass && glass - result.bounds.maxY <= 6, "foot at \(result.bounds.maxY), glass at \(glass)")
        }
        for control in screen.controls {
            #expect(!result.bounds.intersects(control), "the fir covers the control at \(control)")
        }
        if let reply = screen.reply {
            #expect(result.fir.maxX <= reply.minX && reply.minX - result.fir.maxX <= 8, "not just left of the reply button")
        }
        if let tab = screen.trailingTab {
            #expect(result.fir.minX >= tab.minX && result.fir.maxX <= tab.maxX, "not over the trailing tab")
        }
        #expect(result.bounds.minX >= 0 && result.bounds.maxX <= screen.window.width)
    }

    // MARK: Text under the fir

    /// THEMES.md §4 rule 9 exception (#1652): the fir and gift stand over the last lines of what scrolls under them, so every
    /// colour they draw, at the layer's opacity, keeps 4.5:1 between text and its background under it: black on white, black on
    /// the light grouped grey, white on black and white on the dark grouped card.
    @Test func textUnderTheFirKeepsItsContrast() {
        let pairs: [(text: NoelFirPalette.RGB, background: NoelFirPalette.RGB)] = [
            (.init(red: 0, green: 0, blue: 0), .init(red: 1, green: 1, blue: 1)),
            (.init(red: 0, green: 0, blue: 0), .init(red: 0.95, green: 0.95, blue: 0.97)),
            (.init(red: 1, green: 1, blue: 1), .init(red: 0, green: 0, blue: 0)),
            (.init(red: 1, green: 1, blue: 1), .init(red: 0.11, green: 0.11, blue: 0.118))
        ]
        for fill in NoelFirPalette.all {
            for pair in pairs {
                let text = Self.blend(fill, over: pair.text), background = Self.blend(fill, over: pair.background)
                #expect(Self.contrast(text, background) >= 4.5, "\(fill) over \(pair)")
            }
        }
    }

    /// On the pixels, device-independent: the layer drawn over white and over black never moves a pixel further than its
    /// opacity allows, so it is one group at that opacity (overlapping pieces do not add up), and it draws in its frame only.
    @Test func theLayerIsOneGroupAtItsOpacity() async throws {
        let anchor = NoelFirAnchor(barsTop: 791, trailing: 369)
        let expected = try layout(anchor)
        for white in [true, false] {
            let image = try await Self.render(anchor: anchor, background: white ? .white : .black)
            let worst = Self.pixels(of: image).map { white ? 255 - Int($0.min) : Int($0.max) }.max() ?? 0
            // 102 at 40 %; a few levels of colour conversion allowed. Two pieces stacked would reach 163.
            #expect(Double(worst) <= NoelFirPalette.opacity * 255 + 8, "a pixel at \(worst) / 255")
            // The outline is stroked on the shapes' edges, so half of it (under 1 pt) lies outside the frames.
            let inked = Self.pixels(of: image, outside: expected.bounds.insetBy(dx: -2, dy: -2)).filter {
                white ? $0.min < 250 : $0.max > 5
            }
            #expect(inked.isEmpty, "\(inked.count) pixels drawn outside the fir's frame")
            #expect(Self.pixels(of: image).contains { white ? $0.min < 200 : $0.max > 55 }, "no fir drawn")
        }
    }

    /// The fir takes no touch: a control under it, in the same SwiftUI hierarchy as the app's root overlay, still gets the tap,
    /// where an opaque view drawn in its place takes it (the check can fail).
    @Test func aControlUnderTheFirStillGetsTheTap() async throws {
        let anchor = NoelFirAnchor(barsTop: 791, trailing: 369)
        let expected = try layout(anchor)
        let point = CGPoint(x: expected.fir.midX, y: expected.fir.midY)
        let button = UIButton()
        let under = ControlHost(button: button).frame(width: expected.fir.width, height: expected.fir.height)
            .position(x: expected.fir.midX, y: expected.fir.midY)
        #expect(try await Self.hit(point, in: ZStack { under; Self.hosted(anchor: anchor, background: .clear) }, reaches: button))
        let blocker = Color.red.frame(width: expected.fir.width, height: expected.fir.height)
            .position(x: expected.fir.midX, y: expected.fir.midY)
        #expect(try await !Self.hit(point, in: ZStack { under; blocker }.ignoresSafeArea(), reaches: button))
    }

    /// Whether a touch at `point` of a window showing `view` reaches `button`.
    private static func hit(_ point: CGPoint, in view: some View, reaches button: UIButton) async throws -> Bool {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: phone)
        window.rootViewController = UIHostingController(rootView: view.ignoresSafeArea())
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        window.layoutIfNeeded()
        let hit = window.hitTest(point, with: nil)
        return hit === button || hit?.isDescendant(of: button) == true
    }

}

// MARK: Helpers

extension NoelFirTests {
    private static func hosted(anchor: NoelFirAnchor, background: Color) -> some View {
        let anchors = NoelFirAnchors()
        anchors.show(
            UUID(), role: .list,
            screen: NoelFirAnchor.Screen(
                frame: CGRect(x: 0, y: 0, width: anchor.trailing + NoelFirAnchor.listInset, height: anchor.barsTop),
                insets: EdgeInsets()
            )
        )
        return ZStack { background; NoelFirLayer() }
            .environment(anchors)
            .environment(\.dynamicTypeSize, .large)
            .ignoresSafeArea()
    }

    private static func render(anchor: NoelFirAnchor, background: Color) async throws -> UIImage {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: phone)
        window.rootViewController = UIHostingController(rootView: hosted(anchor: anchor, background: background))
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: phone, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    /// The darkest and lightest channel of each pixel of `image`, outside `excluded` when given.
    private static func pixels(of image: UIImage, outside excluded: CGRect? = nil) -> [(min: UInt8, max: UInt8)] {
        guard let cgImage = image.cgImage else { return [] }
        let width = cgImage.width, height = cgImage.height, scale = image.scale
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var result: [(min: UInt8, max: UInt8)] = []
        for index in stride(from: 0, to: data.count, by: 4) {
            if let excluded {
                let point = CGPoint(x: CGFloat((index / 4) % width) / scale, y: CGFloat((index / 4) / width) / scale)
                if excluded.contains(point) { continue }
            }
            let channels = data[index..<index + 3]
            result.append((channels.min() ?? 0, channels.max() ?? 0))
        }
        return result
    }

    private static func blend(_ fill: NoelFirPalette.RGB, over base: NoelFirPalette.RGB) -> NoelFirPalette.RGB {
        let alpha = NoelFirPalette.opacity
        return NoelFirPalette.RGB(
            red: alpha * fill.red + (1 - alpha) * base.red, green: alpha * fill.green + (1 - alpha) * base.green,
            blue: alpha * fill.blue + (1 - alpha) * base.blue
        )
    }

    /// WCAG contrast ratio of two sRGB colours.
    private static func contrast(_ lhs: NoelFirPalette.RGB, _ rhs: NoelFirPalette.RGB) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        func luminance(_ rgb: NoelFirPalette.RGB) -> Double {
            0.2126 * channel(rgb.red) + 0.7152 * channel(rgb.green) + 0.0722 * channel(rgb.blue)
        }
        let lighter = max(luminance(lhs), luminance(rhs)), darker = min(luminance(lhs), luminance(rhs))
        return (lighter + 0.05) / (darker + 0.05)
    }
}

/// A UIKit control in a SwiftUI hierarchy, as the bars' buttons are: what a touch reaches is read with `UIView.hitTest`.
private struct ControlHost: UIViewRepresentable {
    let button: UIButton
    func makeUIView(context: Context) -> UIButton { button }
    func updateUIView(_ uiView: UIButton, context: Context) {}
}
