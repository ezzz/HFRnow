import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// A lookup or search that answers only once its task is cancelled (the test cancels it), so the screen stays in its "searching" state.
private struct Hanging: SmileyLookups, TopicSearching {
    func search(_ text: String, requireAll: Bool) async throws(SmileyLookupError) -> [ForumSmiley] {
        while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        return []
    }

    func wiki(code: String) async throws(SmileyLookupError) -> SmileyWikiDetail { throw .invalidCode }

    func search(_ query: TopicSearchQuery) async throws(TopicSearchError) -> TopicSearchResult {
        while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        throw .missingToken
    }
}

/// #1138: the topic-search progress panel and the smiley search options strip are system glass, not a material or a bar fill.
/// Hosted in a real window (glass needs one); the layer tree is what tells glass from a material.
@MainActor
@Suite(.serialized)
struct GlassLeftoversTests {
    private func window(_ root: some View, scheme: ColorScheme) throws -> (UIWindow, UIHostingController<AnyView>) {
        let host = UIHostingController(rootView: AnyView(root.environment(\.colorScheme, scheme)))
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.effectiveGeometry.coordinateSpace.bounds
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        return (window, host)
    }

    /// Polls (laying out each time) until `condition` holds; false after 15 s, so the caller's expectation ends red.
    private func eventually(_ window: UIWindow, _ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<300 {
            window.rootViewController?.view.layoutIfNeeded()
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    private func classes(of layer: CALayer) -> [String] {
        [String(describing: type(of: layer))] + (layer.sublayers ?? []).flatMap { classes(of: $0) }
    }

    private func classes(of view: UIView) -> [String] {
        [String(describing: type(of: view))] + classes(of: view.layer) + view.subviews.flatMap { classes(of: $0) }
    }

    /// Saves a screenshot and the class names under `TEST_RUNNER_SHOT_DIR` (evidence runs only; nothing without it).
    private func record(_ window: UIWindow, name: String, scheme: ColorScheme) {
        guard let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] else { return }
        let tag = ProcessInfo.processInfo.environment["SHOT_TAG"] ?? "x"
        let base = "\(dir)/\(tag)-\(name)-\(scheme == .dark ? "dark" : "light")"
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: URL(fileURLWithPath: base + ".png"))
        let all = classes(of: window)
        let names = Set(all).sorted().map { key in "\(key) x\(all.filter { $0 == key }.count)" }.joined(separator: "\n")
        try? names.write(toFile: base + ".txt", atomically: true, encoding: .utf8)
    }

    /// A hosted screen: its window, and what cancels its pending work.
    private struct Screen {
        let window: UIWindow
        let model: AnyObject
        let stop: () -> Void
    }

    private func topicSheet(scheme: ColorScheme, searching: Bool) throws -> Screen {
        let model = TopicSearchModel(topic: TopicID(category: .forum(13), topic: 28563), searcher: Hanging())
        model.word = "napolitaine"
        let (window, _) = try window(TopicSearchSheet(model: model, open: { _, _ in }), scheme: scheme)
        let task = searching ? Task { _ = await model.submit() } : nil
        return Screen(window: window, model: model, stop: { task?.cancel(); model.cancel(); window.isHidden = true })
    }

    private func smileySheet(scheme: ColorScheme, searching: Bool = true) throws -> Screen {
        let search = SmileySearchModel(
            lookups: Hanging(), history: SmileySearchHistoryStore(persistence: InMemorySmallStorePersistence())
        )
        let picker = SmileyPickerModel(
            catalogue: [], store: AppSmileyFavoritesStore(persistence: InMemorySmallStorePersistence()), account: "user1",
            search: search
        )
        let (window, _) = try window(SmileyPickerView(model: picker, onInsert: { _ in }), scheme: scheme)
        if searching {
            search.text = "miaou"
            search.submit(requireAll: false)
        }
        return Screen(window: window, model: picker, stop: { search.clear(); window.isHidden = true })
    }

    /// RGB of the pixel at (`fracX`, `fracY`) of the window, as fractions of its size, decoded to 8-bit sRGB.
    private func pixel(_ window: UIWindow, _ fracX: Double, _ fracY: Double) -> [Int] {
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let cgImage = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        var rgba = [UInt8](repeating: 0, count: 4)
        let x = min(cgImage.width - 1, Int(fracX * Double(cgImage.width))), y = min(cgImage.height - 1, Int(fracY * Double(cgImage.height)))
        rgba.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(cgImage, in: CGRect(x: -x, y: -(cgImage.height - 1 - y), width: cgImage.width, height: cgImage.height))
        }
        return rgba.prefix(3).map(Int.init)
    }

    /// The frame, in window coordinates, of the first view whose class name contains `name`.
    private func frame(ofViewNamed name: String, in window: UIWindow) -> CGRect? {
        func find(_ view: UIView) -> UIView? {
            if String(describing: type(of: view)).contains(name) { return view }
            return view.subviews.lazy.compactMap(find).first
        }
        guard let view = find(window) else { return nil }
        return view.convert(view.bounds, to: window)
    }

    /// RGB at window point `point` (see `pixel(_:_:_:)`).
    private func pixel(_ window: UIWindow, at point: CGPoint) -> [Int] {
        pixel(window, point.x / window.bounds.width, point.y / window.bounds.height)
    }

    private func count(_ name: String, in names: [String]) -> Int { names.filter { $0 == name }.count }

    // The class names below are private UIKit/SwiftUI internals, so these tests are coupled to the OS: a rename makes them
    // fail (never pass by accident); re-capture the names with `TEST_RUNNER_SHOT_DIR` (see `record`) and update them then.
    private static let glass = "UIPlatformGlassInteractionView"
    private static let backdrop = "CABackdropLayer"
    /// The glass of a navigation bar's button: the app's own kind on iOS 27, UIKit's platter on iOS 26 (measured on 26.5, #1740).
    /// The panel is `glass` on both, and adds the same 11 backdrop layers.
    private static var barButtonGlass: String {
        if #available(iOS 27, *) { glass } else { "PlatterGlassView" }
    }

    /// The panel adds one glass view to the sheet (a material adds none: the buttons of the bar are the only other glass), and
    /// nothing else under it: a material kept under the glass adds backdrop layers (11 with glass alone, 13 with both). The exact
    /// count is OS-coupled like the class names: an OS update that changes it fails here, and is re-captured then.
    @Test(arguments: [ColorScheme.light, .dark])
    func theTopicSearchProgressPanelIsGlass(scheme: ColorScheme) async throws {
        let idleScreen = try topicSheet(scheme: scheme, searching: false)
        defer { idleScreen.stop() }
        let idleReady = try await eventually(idleScreen.window) {
            count(Self.barButtonGlass, in: classes(of: idleScreen.window)) >= 2
        }
        #expect(idleReady, "the bar's two buttons have no glass")
        let idle = classes(of: idleScreen.window)
        idleScreen.stop()

        let screen = try topicSheet(scheme: scheme, searching: true)
        defer { screen.stop() }
        let glassFound = try await eventually(screen.window) {
            count(Self.glass, in: classes(of: screen.window)) > count(Self.glass, in: idle)
        }
        #expect(glassFound)
        record(screen.window, name: "topicsearch", scheme: scheme)
        let searching = classes(of: screen.window)
        #expect(count(Self.glass, in: searching) == count(Self.glass, in: idle) + 1)
        #expect(count(Self.backdrop, in: searching) - count(Self.backdrop, in: idle) == 11)
    }

    /// The search bar (the field, and « Tous les mots clés » under it, #1692) is a system bottom bar (a scroll-edge pocket bar) with
    /// no fill: its left margin, outside the field and the switch, shows the page, where `.background(.bar)` tinted it (5 levels
    /// in light).
    @Test(arguments: [ColorScheme.light, .dark])
    func theSmileySearchBarIsASystemBottomBar(scheme: ColorScheme) async throws {
        let screen = try smileySheet(scheme: scheme)
        defer { screen.stop() }
        let found = try await eventually(screen.window) {
            classes(of: screen.window).contains { $0.contains("ScrollPocketBarInteraction") }
        }
        #expect(found)
        // The bar is on screen at rest since #1692, so it no longer appears only once the search has started: `submit` runs its
        // task on a later turn, and the phase leaves `.library` then. Wait for it (the old bar was shown only for a search, so
        // finding it was waiting for it).
        let searching = try await eventually(screen.window) { (screen.model as? SmileyPickerModel)?.search?.isSearching == true }
        #expect(searching, "the search never left the catalogue")
        record(screen.window, name: "smiley", scheme: scheme)
        let bar = try #require(frame(ofViewNamed: "ScrollPocketBarInteraction", in: screen.window))
        let page = pixel(screen.window, 0.5, 0.7)
        #expect(!page.isEmpty)
        // The field and the switch are drawn a frame after the bar (polled), in its content column: a blank render or a hidden
        // strip would show the page everywhere and time out red.
        let content = (1...9).map { CGPoint(x: bar.minX + 24 + (bar.width - 48) * Double($0) / 10, y: bar.minY + bar.height * 0.5) }
            + (1...9).map { CGPoint(x: bar.maxX - 24, y: bar.minY + bar.height * Double($0) / 10) }
        let drawn = try await eventually(screen.window) {
            content.contains { point in !zip(pixel(screen.window, at: point), page).allSatisfy { abs($0 - $1) <= 1 } }
        }
        #expect(drawn, "nothing drawn in the bar \(bar) against the page \(page)")
        // The margin left of the content (16 pt padding): no fill. Beside the switch's row only: a fill covers the whole bar, and higher
        // up the margin has the soft shadow of the glass way back (legacy's, #545; 2 levels in light on iOS 26).
        for fraction in [0.7, 0.75, 0.8] {
            let margin = pixel(screen.window, at: CGPoint(x: bar.minX + 4, y: bar.minY + bar.height * fraction))
            #expect(zip(margin, page).allSatisfy { abs($0 - $1) <= 1 }, "y \(fraction): \(margin) against the page \(page)")
        }
    }

    /// #1684: the bar is on screen at rest too (no search, no focus): the field and « Tous les mots clés » were only shown above the
    /// keyboard, which is why testers did not find the switch. Without a search the picker still draws the bar.
    @Test(arguments: [ColorScheme.light, .dark])
    func theSmileySearchBarShowsAtRest(scheme: ColorScheme) async throws {
        let screen = try smileySheet(scheme: scheme, searching: false)
        defer { screen.stop() }
        let found = try await eventually(screen.window) {
            classes(of: screen.window).contains { $0.contains("ScrollPocketBarInteraction") }
        }
        #expect(found, "no bottom bar at rest")
        #expect((screen.model as? SmileyPickerModel)?.search?.isSearching == false)
        let bar = try #require(frame(ofViewNamed: "ScrollPocketBarInteraction", in: screen.window))
        let page = pixel(screen.window, 0.5, 0.2)
        // The bar holds two rows (field, switch). Probe only below the field (its glass reaches about 9 pt below the text
        // field): at the right end, where the switch's track is, down to the bar's bottom. A switch hidden by `.opacity(0)` or a
        // condition draws nothing there, whatever the bar's height or safe area.
        let field = try #require(frame(ofViewNamed: "TextField", in: screen.window), "no text field in the bar")
        #expect(field.minY >= bar.minY, "the text field \(field) is outside the bar \(bar)")
        let top = field.maxY + 12
        #expect(top < bar.maxY - 4, "no room under the field \(field) in the bar \(bar)")
        let column = stride(from: top, to: bar.maxY - 2, by: 4).map { CGPoint(x: bar.maxX - 40, y: $0) }
        let drawn = try await eventually(screen.window) {
            column.contains { point in !zip(pixel(screen.window, at: point), page).allSatisfy { abs($0 - $1) <= 1 } }
        }
        #expect(drawn, "no switch under the field \(field) in the bar \(bar)")
    }
}
