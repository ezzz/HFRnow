import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1652: the fir measured and shot on the app's real root over `AppStoreFixtures`' invented data (`userN` pseudos), Noël soft in
/// light, on a list and in the reader, for each window the simulator stands in for. Skipped unless `NOELFIR_SHOT_DIR` names a folder
/// (`TEST_RUNNER_NOELFIR_SHOT_DIR` for `xcodebuild test`), so CI pays nothing. Each case writes `<name>.png` and `<name>.txt`: the
/// window's insets, the frames of the bottom bars' controls and of the fir, read from the hierarchy.
@MainActor
@Suite(.serialized, .enabled(if: NoelFirShotFolder.url != nil))
struct NoelFirShotTests {
    static var folder: URL? { NoelFirShotFolder.url }
    /// The window's fir anchors, read after each shot (the decorations take a host's store).
    private let anchors = NoelFirAnchors(pad: UIDevice.current.userInterfaceIdiom == .pad)

    /// The window: the simulator's own screen (`native`), or an emulated one, as `AppStoreRig` and `ReaderCoverRailHostedTests` do.
    enum Shape: String, CaseIterable, Sendable {
        case native, duoInnerLandscape, duoInnerPortrait, pad
    }

    @Test(arguments: Shape.allCases)
    func list(shape: Shape) async throws {
        let (rig, window) = try host(shape)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(3, in: window)
        try await Task.sleep(for: .seconds(1.5))
        try await record(window, rig: rig, name: "\(prefix)-\(shape.rawValue)-list")
    }

    @Test(arguments: Shape.allCases)
    func reader(shape: Shape) async throws {
        let (rig, window) = try host(shape)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(3, in: window)
        let topic = AppStoreFixtures.summary(0)
        rig.root.favorites.selectedTopic = topic
        try await rig.waitForReader(rig.root.favorites.reader(for: topic), in: window)
        try await record(window, rig: rig, name: "\(prefix)-\(shape.rawValue)-reader")
    }

    private var prefix: String { ProcessInfo.processInfo.environment["NOELFIR_SHOT_PREFIX"] ?? "shot" }

    private func host(_ shape: Shape) throws -> (AppStoreRig, UIWindow) {
        let rig = try AppStoreRig(initial: .tab(.favorites), replies: true)
        rig.theme.mode = .light
        rig.seasonal.select(.noelSoft)
        // No falling flake: two renders differ by the fir alone.
        rig.seasonal.animationsEnabled = false
        #expect(rig.seasonal.drawnTheme == .noelSoft)
        var view = AnyView(RootLayout(model: rig.root, environment: rig.environment))
        var size: CGSize?
        var regular = false
        switch shape {
        case .native: break
        case .duoInnerLandscape, .duoInnerPortrait:
            view = AnyView(view.environment(\.rootLayoutIdiom, .phone).environment(\.tabSplitIdiom, .phone)
                .environment(\.rootLayoutModelIdentifier, "iPhone18,1"))
            size = shape == .duoInnerLandscape ? CGSize(width: 890, height: 626) : CGSize(width: 1004, height: 1427)
            regular = true
        case .pad:
            view = AnyView(view.environment(\.rootLayoutIdiom, .pad).environment(\.tabSplitIdiom, .pad))
            size = CGSize(width: 820, height: 1180)
            regular = true
        }
        let seasonal = rig.seasonal
        let themed = view
            .environment(rig.accounts).environment(rig.general).environment(rig.appLock).environment(seasonal)
            .environment(rig.experimental)
            .appTypography(rig.general.textScale, density: rig.general.listDensity)
            .appTheme(rig.theme, seasonal: seasonal.drawnTheme)
            .seasonalDecorations(seasonal, isCovered: { false })
            .environment(anchors)
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let host = UIHostingController(rootView: themed)
        host.overrideUserInterfaceStyle = .light
        if regular {
            host.traitOverrides.horizontalSizeClass = .regular
            host.traitOverrides.verticalSizeClass = .regular
        }
        let window = UIWindow(windowScene: scene)
        if let size { window.frame = CGRect(origin: .zero, size: size) }
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.isHidden = false
        // An emulated window larger than the simulator's screen gets no bottom inset: a home indicator's 20 pt (iPad, the Duo).
        if size != nil, window.safeAreaInsets.bottom == 0 { host.additionalSafeAreaInsets.bottom = 20 }
        window.layoutIfNeeded()
        return (rig, window)
    }

    /// Writes the shot and the frames, then measures the fir as drawn: the pixels that change when « Sapin et cadeau » goes off
    /// (no flake falls: animations are off). Red before #1652 (0.9 line): the fir must be three body lines tall (±10 %, the snow
    /// under it included) and cover none of the bars' controls. Where it stands against the reply button is `NoelFirTests`' check,
    /// on these measurements (the bar buttons carry no label to find the reply by).
    private func record(_ window: UIWindow, rig: AppStoreRig, name: String) async throws {
        let folder = try #require(Self.folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = Self.render(window)
        try #require(image.pngData()).write(to: folder.appending(path: "\(name).png"))
        rig.seasonal.firEnabled = false
        try await Task.sleep(for: .seconds(0.6))
        let bare = Self.render(window)
        rig.seasonal.firEnabled = true
        let fir = Self.difference(image, bare)
        let line = UIFont.preferredFont(forTextStyle: .body).lineHeight
        var lines = ["window \(window.bounds.size) safe \(window.safeAreaInsets)"]
        lines.append("root safe \(window.rootViewController?.view.safeAreaInsets ?? .zero)")
        lines.append("body line \(line)")
        lines.append("anchor \(anchors.current.map { "barsTop \($0.barsTop) trailing \($0.trailing)" } ?? "none")")
        lines += anchors.reports.map { "screen \($0)" }
        lines.append("fir drawn \(fir.map(Self.text) ?? "none") height \(fir?.height ?? 0) = \((fir?.height ?? 0) / line) lines")
        defer { try? lines.joined(separator: "\n").write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8) }
        // The bars' controls (bar buttons, tabs, the page bubble) and the tab bar's platter, as UIKit lays them out.
        var controls: [CGRect] = []
        // On screen only: a tab bar the reader hides keeps its views, under a hidden or transparent ancestor.
        for view in Self.views(in: window)
        where view.window != nil && sequence(first: view, next: \.superview).allSatisfy({ !$0.isHidden && $0.alpha > 0.01 }) {
            let kind = String(describing: type(of: view))
            let frame = view.convert(view.bounds, to: window)
            guard view is UITabBar || view is UIToolbar || kind.contains("Platter")
                    || (view is UIControl && frame.minY > window.bounds.height - 260) else { continue }
            if view is UIControl || kind.contains("ItemPlatter") { controls.append(frame) }
            lines.append("view \(kind) \(Self.text(frame))")
        }
        let drawn = try #require(fir, "no fir drawn")
        #expect(abs(drawn.height - 3 * line) <= 0.1 * 3 * line, "the fir is \(drawn.height) pt, not three lines")
        for control in controls {
            #expect(!drawn.intersects(control), "the fir covers a control at \(Self.text(control))")
        }
    }

    private static func render(_ window: UIWindow) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    /// The bounding box, in points, of the pixels that differ by more than 6 / 255 between two renders of one size.
    private static func difference(_ lhs: UIImage, _ rhs: UIImage) -> CGRect? {
        guard let left = pixels(lhs), let right = pixels(rhs), left.data.count == right.data.count else { return nil }
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for index in stride(from: 0, to: left.data.count, by: 4)
        where (0..<3).contains(where: { abs(Int(left.data[index + $0]) - Int(right.data[index + $0])) > 6 }) {
            let x = (index / 4) % left.width, y = (index / 4) / left.width
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, x)
            maxY = max(maxY, y)
        }
        guard maxX >= 0 else { return nil }
        let scale = lhs.scale
        return CGRect(x: CGFloat(minX) / scale, y: CGFloat(minY) / scale,
                      width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)
    }

    private static func pixels(_ image: UIImage) -> (data: [UInt8], width: Int)? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width, height = cgImage.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (data, width)
    }

    private static func text(_ rect: CGRect) -> String {
        "x \(Int(rect.minX))-\(Int(rect.maxX)) y \(Int(rect.minY))-\(Int(rect.maxY))"
    }

    private static func views(in view: UIView) -> [UIView] { [view] + view.subviews.flatMap { views(in: $0) } }
}

/// Where `NoelFirShotTests` writes; nil skips the suite.
enum NoelFirShotFolder {
    nonisolated static var url: URL? {
        ProcessInfo.processInfo.environment["NOELFIR_SHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}
