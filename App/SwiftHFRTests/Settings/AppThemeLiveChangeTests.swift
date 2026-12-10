import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The path of `PoppedRoot`, so a test can pop the pushed screen.
@MainActor @Observable
private final class StackPath {
    var screens = [1]
}

/// A stack whose root is a screen that paints nothing, with a pushed screen over it (the test pops it): the root is covered, so
/// out of the window, while the change happens (review r2 of #1675).
private struct PoppedRoot: View {
    let model: ThemeSettingsModel
    let path: StackPath
    var themed = true
    var body: some View {
        @Bindable var path = path
        NavigationStack(path: $path.screens) {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
                .navigationDestination(for: Int.self) { _ in
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
                }
        }
        .appTheme(model)
    }
}

/// A full-screen cover holding a screen with no stack, as the composer's (`ReaderComposerPresenter.swift:55`).
private struct CoverRoot: View {
    let model: ThemeSettingsModel
    var themed = true
    var body: some View {
        Color.clear
            .fullScreenCover(isPresented: .constant(true)) {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
            }
            .appTheme(model)
    }
}

/// The Plus tab (`RootTabsView`): a tab whose stack pushed a screen by `navigationDestination(item:)` over its root (review r3).
private struct PlusTabRoot: View {
    let model: ThemeSettingsModel
    var themed = true
    @State private var entry: Int? = 1
    var body: some View {
        TabView {
            Tab("Plus", systemImage: "ellipsis") {
                NavigationStack {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
                        .navigationDestination(item: $entry) { _ in
                            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
                        }
                }
            }
        }
        .appTheme(model)
    }
}

/// A split view collapsed by a compact width, as the iPhone's Catégories, Favoris and Messages (`RootTabsView.swift:88,108`,
/// `MessagesRootView.swift:16`), with screens that paint nothing (review r3).
private struct CollapsedSplitRoot: View {
    let model: ThemeSettingsModel
    var themed = true
    var body: some View {
        NavigationSplitView {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
        } content: {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
        } detail: {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground(themed)
        }
        .appTheme(model)
    }
}

/// #1673: a screen outlives a change of theme or style, so the container's own fill must come back when it goes back to the
/// system's (`ScreenFillCarrier`), pixel for pixel against the same screen without the modifier, over a red host view.
extension AppThemeTests {
    nonisolated static let liveKinds = ["list", "plain", "pushed", "split", "sheet", "cover", "popped", "plus-tab", "collapsed"]

    /// `screen(_:_:themed:)` and the roots of this file. `path` pops the « popped » kind.
    private func liveScreen(_ kind: String, _ model: ThemeSettingsModel, themed: Bool, path: StackPath = StackPath()) -> AnyView {
        switch kind {
        case "cover": AnyView(CoverRoot(model: model, themed: themed))
        case "popped": AnyView(PoppedRoot(model: model, path: path, themed: themed))
        case "plus-tab": AnyView(PlusTabRoot(model: model, themed: themed))
        case "collapsed": AnyView(CollapsedSplitRoot(model: model, themed: themed))
        default: screen(kind, model, themed: themed)
        }
    }

    /// The window of `kind`: an iPhone's compact width for the Plus tab and the collapsed split, as `aCollapsedSplitViewShowsTheDarkStyle`.
    private func liveSize(_ kind: String) -> CGSize {
        ["plus-tab", "collapsed"].contains(kind) ? CGSize(width: 320, height: 600) : CGSize(width: 1100, height: 700)
    }

    /// Shows `kind` over a red host view; a compact kind is required to be compact.
    private func showLive(_ kind: String, _ model: ThemeSettingsModel, themed: Bool, path: StackPath) async throws -> UIWindow {
        let window = try show(liveScreen(kind, model, themed: themed, path: path), size: liveSize(kind), host: .red)
        if liveSize(kind).width < 400 {
            let compact = await until { window.rootViewController?.traitCollection.horizontalSizeClass == .compact }
            try #require(compact, "\(kind): this window is not compact-width")
        }
        return window
    }

    /// The control: the same screen without the modifier, in Standard, a popped stack already on its root.
    private func control(_ kind: String, mode: Int, scheme: UIUserInterfaceStyle) async throws -> [[Int]] {
        let path = StackPath()
        path.screens = []
        let window = try await showLive(kind, themeModel(mode: mode, style: 0), themed: false, path: path)
        defer { window.isHidden = true }
        return await settled(window, scheme)
    }

    /// Samples `window` once settled in `scheme`.
    private func settled(_ window: UIWindow, _ scheme: UIUserInterfaceStyle) async -> [[Int]] {
        _ = await until { window.traitCollection.userInterfaceStyle == scheme }
        try? await Task.sleep(for: .milliseconds(600))
        _ = samples(of: window)
        try? await Task.sleep(for: .milliseconds(200))
        return samples(of: window)
    }

    private func report(_ after: [[Int]], _ control: [[Int]]) -> String {
        let differing = zip(after, control).enumerated().filter { $0.element.0 != $0.element.1 }
        return "\(differing.count) of 48, \(differing.prefix(3).map { "\($0.offset): \($0.element.0) vs \($0.element.1)" })"
    }

    /// Changes a shown screen from a theme or Legacy's Darker to Standard. `start` is `<from> <mode>`, mode 0 light, 1 dark. On
    /// 5e378ff2 and on 8febf433 a stack root and a pushed screen showed the red host over the whole window.
    @Test(arguments: AppThemeTests.liveKinds, ["og-gris 0", "og-gris 1", "darker 0", "darker 1"])
    func afterALiveChangeToStandardAScreenIsPixelIdenticalToOneWithoutTheModifier(kind: String, start: String) async throws {
        let parts = start.split(separator: " ")
        let from = String(parts[0]), mode = Int(parts[1]) ?? 0
        let scheme: UIUserInterfaceStyle = mode == 1 ? .dark : .light
        let model = themeModel(mode: mode, style: from == "darker" ? 1 : 0)
        if from != "darker" { model.select(model.catalog.theme(id: from)) }
        let path = StackPath()
        let window = try await showLive(kind, model, themed: true, path: path)
        defer { window.isHidden = true }
        let before = await settled(window, from == "og-gris" ? window.traitCollection.userInterfaceStyle : scheme)
        model.select(model.catalog.theme(id: "legacy"))
        model.darkStyle = .standard
        _ = await settled(window, scheme)
        // The « popped » root was covered during the change; it comes back now.
        path.screens = []
        let after = await settled(window, scheme)
        let control = try await control(kind, mode: mode, scheme: scheme)
        #expect(after == control, "\(kind), \(from) → Standard, mode \(mode): \(report(after, control))")
        // The check can fail: the screen showed the theme or the style before the change (Darker in light paints a stack as the
        // system does; the cover has no container to paint).
        if from != "darker" || mode == 1, kind != "cover" {
            #expect(before != control, "\(kind): \(from), mode \(mode) showed nothing")
        }
    }

    /// A Legacy user trying a theme: Standard → OG gris → Standard, then iOS flips the appearance. The fill given back follows the
    /// flip (review r2: a colour captured at first sight could have been resolved for one appearance).
    @Test(arguments: ["plain", "pushed", "popped", "plus-tab", "collapsed"], [0, 1])
    func aFillGivenBackFollowsALaterFlip(kind: String, mode: Int) async throws {
        let model = themeModel(mode: mode, style: 0)
        let first: UIUserInterfaceStyle = mode == 1 ? .dark : .light, flipped: UIUserInterfaceStyle = mode == 1 ? .light : .dark
        let path = StackPath()
        let window = try await showLive(kind, model, themed: true, path: path)
        defer { window.isHidden = true }
        _ = await settled(window, first)
        model.select(model.catalog.theme(id: "og-gris"))
        try? await Task.sleep(for: .milliseconds(600))
        model.select(model.catalog.theme(id: "legacy"))
        _ = await settled(window, first)
        path.screens = []
        _ = await settled(window, first)
        model.mode = mode == 1 ? .light : .dark
        let after = await settled(window, flipped)
        let control = try await control(kind, mode: 1 - mode, scheme: flipped)
        #expect(after == control, "\(kind), mode \(mode) then flipped: \(report(after, control))")
    }
}
