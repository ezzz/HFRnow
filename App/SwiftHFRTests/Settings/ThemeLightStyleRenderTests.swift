import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1221: « Doux » reaches the screen. `ThemeLightStyleTests` checks the tokens; these render a list through the real modifiers
/// (`ThemedSection`, `listLookRows()`, `themedListRow()`) and read pixels, so removing the wiring from any of them fails here.
@MainActor
@Suite(.serialized)
struct ThemeLightStyleRenderTests {
    private struct Rgb {
        let red: Int, green: Int, blue: Int
    }

    private static let douxRow = Rgb(red: 0xFB, green: 0xFA, blue: 0xF7)
    private static let douxSeparator = Rgb(red: 0xD6, green: 0xD3, blue: 0xC8)

    private var doux: ThemeAppearance {
        var appearance = ThemeAppearance.standard
        appearance.lightStyle = .doux
        return appearance
    }

    /// A gallery theme under the « Doux » picker value: its own list colours own the rows, so « Doux » must add nothing.
    private func galleryTheme() throws -> ThemeAppearance {
        let theme = try JSONDecoder().decode(ThemeDefinition.self, from: ThemeFixtures.data("test-theme"))
        var result = ThemeAppearance.standard
        result.lightStyle = .doux
        result.themeVariants = theme.variants
        return result
    }

    // MARK: Lists

    /// Rows of a `ThemedSection` (Réglages): the first path, with a `position`.
    private struct Sections: View {
        var body: some View {
            List {
                ThemedSection("A") { ForEach(0..<3, id: \.self) { _ in Text("").frame(height: 60) } }
            }
            .listStyle(.insetGrouped)
        }
    }

    /// Rows of a list through `listLookRows()` (topics, Messages, forums).
    private struct LookRows: View {
        var body: some View {
            List { ForEach(0..<3, id: \.self) { _ in Text("").frame(height: 60).listLookRows() } }
                .listStyle(.insetGrouped)
        }
    }

    /// Rows of a list with a selection, through `listLookRow(isSelected:)`; the second row is selected.
    private struct SelectableRows: View {
        var body: some View {
            List { ForEach(0..<3, id: \.self) { index in Text("").frame(height: 60).listLookRow(isSelected: index == 1) } }
                .listStyle(.insetGrouped)
        }
    }

    /// The large-title row of a main screen, through `listLookTitleRow()`.
    private struct TitleRow: View {
        var body: some View {
            List { Section { Text("").frame(height: 60).listLookTitleRow() } }.listStyle(.insetGrouped)
        }
    }

    /// The iPad sidebar: `themedListRow` on rows that sit in no card (no `position`).
    private struct Sidebar: View {
        var body: some View {
            List { ForEach(0..<3, id: \.self) { _ in Text("").frame(height: 60).themedListRow(isSelected: false) } }
                .listStyle(.sidebar)
        }
    }

    // MARK: Pixels

    private struct Frame {
        let width: Int, height: Int, scale: CGFloat
        let data: [UInt8]

        /// Whether a pixel of the column `x` points from the left is within 3 of `colour` on each channel.
        func contains(_ colour: Rgb, atX x: CGFloat = 150) -> Bool {
            let column = Int(x * scale)
            return (0..<height).contains { row in
                let offset = (row * width + column) * 4
                return abs(Int(data[offset]) - colour.red) <= 3 && abs(Int(data[offset + 1]) - colour.green) <= 3
                    && abs(Int(data[offset + 2]) - colour.blue) <= 3
            }
        }
    }

    private func render(
        _ root: some View, appearance: ThemeAppearance, look: ListLook = .classic, style: UIUserInterfaceStyle = .light
    ) async throws -> Frame {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 300, height: 500)
        window.overrideUserInterfaceStyle = style
        let list = root.environment(\.listLook, look).environment(\.themeAppearance, appearance)
        window.rootViewController = UIHostingController(rootView: list)
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(800))
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = try #require(image.cgImage)
        var data = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let context = CGContext(
            data: &data, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        return Frame(width: cgImage.width, height: cgImage.height, scale: image.scale, data: data)
    }

    // MARK: « Doux » in light

    /// A classic row is `#FBFAF7` through each entry point, and the separators are `#D6D3C8`; under « Blanc » neither appears.
    @Test func aClassicRowIsWarmUnderDouxAndUnchangedUnderBlanc() async throws {
        let sections = try await render(Sections(), appearance: doux)
        #expect(sections.contains(Self.douxRow), "ThemedSection row")
        #expect(sections.contains(Self.douxSeparator), "ThemedSection separator")
        let rows = try await render(LookRows(), appearance: doux)
        #expect(rows.contains(Self.douxRow), "listLookRows row")
        #expect(rows.contains(Self.douxSeparator), "listLookRows separator")
        let selectable = try await render(SelectableRows(), appearance: doux)
        #expect(selectable.contains(Self.douxRow), "listLookRow unselected row")
        #expect(selectable.contains(Self.douxSeparator), "listLookRow separator")
        #expect(try await render(TitleRow(), appearance: doux).contains(Self.douxRow), "listLookTitleRow card")

        for root in [AnyView(Sections()), AnyView(LookRows())] {
            let blanc = try await render(root, appearance: .standard)
            #expect(!blanc.contains(Self.douxRow) && !blanc.contains(Self.douxSeparator))
        }
    }

    // MARK: What stays unchanged

    /// Dark keeps the system's card and separators.
    @Test func darkIsUnchanged() async throws {
        for root in [AnyView(Sections()), AnyView(LookRows())] {
            let frame = try await render(root, appearance: doux, style: .dark)
            #expect(!frame.contains(Self.douxRow) && !frame.contains(Self.douxSeparator))
            // The system's dark card, not an explicit grouped-secondary fill (#2C2C2E would be the elevated level).
            #expect(frame.contains(Rgb(red: 0x1C, green: 0x1C, blue: 0x1E)), "system dark card")
        }
    }

    /// The dense look keeps its clear rows and the system's separators.
    @Test func theDenseLookStaysClear() async throws {
        for root in [AnyView(Sections()), AnyView(LookRows())] {
            let frame = try await render(root, appearance: doux, look: .dense)
            #expect(!frame.contains(Self.douxRow) && !frame.contains(Self.douxSeparator))
        }
    }

    /// A row with no `position` (the iPad sidebar) is untouched.
    @Test func theSidebarIsUnchanged() async throws {
        let frame = try await render(Sidebar(), appearance: doux)
        #expect(!frame.contains(Self.douxRow) && !frame.contains(Self.douxSeparator))
    }

    /// A gallery theme's list colours own its rows: the « Doux » picker value adds nothing.
    @Test func aGalleryThemeIgnoresDoux() async throws {
        let theme = try galleryTheme()
        for root in [AnyView(Sections()), AnyView(LookRows())] {
            let frame = try await render(root, appearance: theme)
            #expect(!frame.contains(Self.douxRow))
        }
    }
}
