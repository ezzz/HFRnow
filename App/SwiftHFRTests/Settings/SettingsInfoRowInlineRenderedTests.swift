import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1495 (operator decision of 2026-11-29): every ⓘ of Réglages shows its explanation inline under the row, as Réglages › Expérimental's
/// does, never in a bubble over the screen. Measured on the pixels of a hosted Form drawn in red, like
/// `ExperimentalRowLayoutRenderedTests`: the same row is rendered with its explanation hidden and shown; the explanation is the red ink
/// that appears, it must appear under the control and leave the row's own frame (the switch or picker and its title; the ⓘ left
/// out) exactly as it was.
@MainActor
@Suite(.serialized)
struct SettingsInfoRowInlineRenderedTests {
    /// A former bubble row: its name and the row, hosted with its explanation shown or hidden.
    struct Case: CustomTestStringConvertible, Sendable {
        let name: String
        let make: @MainActor @Sendable (_ explained: Bool) -> AnyView

        var testDescription: String { name }
    }

    nonisolated static let cases: [Case] = [
        Case(name: "Bouton +") { explained in
            AnyView(ReplyButtonRow(topics: TopicsSettingsModel(store: InMemorySettingsStore()), showsExplanation: explained))
        },
        Case(name: "Navigateur par défaut") { explained in
            AnyView(DefaultBrowserRow(general: GeneralSettingsModel(store: InMemorySettingsStore()), showsExplanation: explained))
        },
        Case(name: "Minimum de citations") { explained in
            AnyView(FilterMinimumQuotesRow(general: GeneralSettingsModel(store: InMemorySettingsStore()), showsExplanation: explained))
        },
        Case(name: "Synchro iCloud") { explained in
            AnyView(AccountSyncRow(isOn: .constant(false), showsExplanation: explained))
        }
    ]

    /// What one render shows.
    struct Shot {
        let pixels: [UInt8]
        let width: Int
        let height: Int
        /// The row's cell frame in the window, in points.
        let cell: CGRect
    }

    private static let scale: CGFloat = 3

    private static func firstCell(in view: UIView) -> UICollectionViewCell? {
        if let found = view as? UICollectionViewCell { return found }
        for sub in view.subviews {
            if let found = firstCell(in: sub) { return found }
        }
        return nil
    }

    private func shoot(_ row: Case, explained: Bool, size: DynamicTypeSize, width: CGFloat) async throws -> Shot {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.frame = CGRect(x: 0, y: 0, width: width, height: 900)
        let form = NavigationStack { Form { row.make(explained) }.scrollContentBackground(.hidden).background(Color.white) }
            .foregroundStyle(.red)
            .environment(\.dynamicTypeSize, size)
        window.rootViewController = UIHostingController(rootView: form)
        window.isHidden = false
        defer { window.isHidden = true }
        try? await Task.sleep(for: .milliseconds(400))
        window.layoutIfNeeded()
        let cell = try #require(Self.firstCell(in: window), "no list cell")
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: Self.format()).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = try #require(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8,
                bytesPerRow: cgImage.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
            return true
        }
        try #require(drawn, "no bitmap context")
        return Shot(
            pixels: pixels, width: cgImage.width, height: cgImage.height, cell: cell.convert(cell.bounds, to: window)
        )
    }

    private static func format() -> UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return format
    }

    private static func isRed(_ shot: Shot, _ xPos: Int, _ yPos: Int) -> Bool {
        let offset = (yPos * shot.width + xPos) * 4
        let red = Int(shot.pixels[offset]), green = Int(shot.pixels[offset + 1]), blue = Int(shot.pixels[offset + 2])
        return red - green > 40 && red - blue > 40
    }

    /// Red pixels of `shot` under `rowBottom` (the bottom of the row without its explanation), within the cell.
    private static func inkBelow(_ shot: Shot, rowBottom: CGFloat) -> Int {
        let top = min(shot.height, Int(rowBottom * scale))
        let bottom = min(shot.height, Int(shot.cell.maxY * scale))
        guard top < bottom else { return 0 }
        var count = 0
        for yPos in top..<bottom { for xPos in 0..<shot.width where isRed(shot, xPos, yPos) { count += 1 } }
        return count
    }

    private static func isInked(_ shot: Shot, _ xPos: Int, _ yPos: Int) -> Bool {
        let offset = (yPos * shot.width + xPos) * 4
        return Int(shot.pixels[offset]) + Int(shot.pixels[offset + 1]) + Int(shot.pixels[offset + 2]) < 3 * 245
    }

    /// The columns of the cell left of the ⓘ: the ink of the row without its explanation, grouped in bands from the right edge, the
    /// last band being the ⓘ (the control, a 12 pt gap before it, is the one before); its icon fills when the explanation shows, so
    /// it is left out.
    private static func columnsLeftOfInfo(_ hidden: Shot) throws -> Range<Int> {
        let top = max(0, Int(hidden.cell.minY * scale)), bottom = min(hidden.height, Int(hidden.cell.maxY * scale))
        let inked = (Int(hidden.cell.minX * scale)..<min(hidden.width, Int(hidden.cell.maxX * scale))).filter { xPos in
            (top..<bottom).contains { isInked(hidden, xPos, $0) }
        }
        let last = try #require(inked.last, "no ink in the row")
        var first = last
        for xPos in inked.reversed() where xPos >= first - 1 { first = xPos }
        return Int(hidden.cell.minX * scale)..<first
    }

    /// The first and last rows with ink (a non-white pixel) in the cell, within `columns`, in pixels.
    private static func inkRows(_ shot: Shot, columns: Range<Int>) throws -> ClosedRange<Int> {
        let top = max(0, Int(shot.cell.minY * scale)), bottom = min(shot.height, Int(shot.cell.maxY * scale))
        let rows = (top..<bottom).filter { yPos in columns.contains { isInked(shot, $0, yPos) } }
        return try #require(rows.first, "no ink in the row")...(try #require(rows.last))
    }

    /// Whether `shot` has ink within `slack` pixels of (`xPos`, `yPos`): a control a fraction of a point lower or higher, as the taller
    /// cell sets it, redraws the same shapes with other anti-aliasing.
    private static func hasInkNear(_ shot: Shot, _ xPos: Int, _ yPos: Int, slack: Int) -> Bool {
        for deltaY in -slack...slack {
            for deltaX in -slack...slack {
                let nearX = xPos + deltaX, nearY = yPos + deltaY
                if nearX >= 0, nearX < shot.width, nearY >= 0, nearY < shot.height, isInked(shot, nearX, nearY) { return true }
            }
        }
        return false
    }

    /// Inked pixels over the control's rows (from the first to the last row of ink of the row without its explanation, the ⓘ's
    /// column left out) that one shot has and the other has no ink near: the explanation inking over the control. The shots are
    /// aligned on their first row of ink, the taller cell may set the control a pixel or two lower than the shorter one centred it.
    private static func changedOverControl(_ hidden: Shot, _ shown: Shot) throws -> Int {
        let columns = try columnsLeftOfInfo(hidden)
        let control = try inkRows(hidden, columns: columns)
        let shift = try inkRows(shown, columns: columns).lowerBound - control.lowerBound
        var count = 0
        for yPos in control {
            for xPos in columns {
                if isInked(hidden, xPos, yPos), !hasInkNear(shown, xPos, yPos + shift, slack: 2) { count += 1 }
                if isInked(shown, xPos, yPos + shift), !hasInkNear(hidden, xPos, yPos, slack: 2) { count += 1 }
            }
        }
        return count
    }

    /// From the smallest Dynamic Type size to an accessibility one, on an iPhone 18 Pro width and the wide width of #1128's screenshot.
    private static let sizes: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xxxLarge, .accessibility3]
    private static let widths: [CGFloat] = [402, 700]

    @Test(arguments: cases)
    func theExplanationShowsUnderTheRowAndNeverOnTheControl(row: Case) async throws {
        for size in Self.sizes {
            for width in Self.widths {
                let label = "\(row.name) \(size) \(Int(width)) pt"
                let hidden = try await shoot(row, explained: false, size: size, width: width)
                let shown = try await shoot(row, explained: true, size: size, width: width)
                let added = Self.inkBelow(shown, rowBottom: hidden.cell.maxY) - Self.inkBelow(hidden, rowBottom: hidden.cell.maxY)
                // Inline: the explanation is ink under the row as it was; a bubble leaves the row as it was.
                #expect(added > 1000, "\(label): the explanation is not inline under the row (\(added) px)")
                #expect(shown.cell.height > hidden.cell.height + 10, "\(label): the row did not grow")
                // The cell grows downward only: the control is where it was, and nothing of the explanation is on it.
                let changed = try Self.changedOverControl(hidden, shown)
                #expect(changed == 0, "\(label): \(changed) px changed inside the control's frame")
            }
        }
    }
}
