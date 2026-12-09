import SwiftUI
import UIKit

// Port of Classes/HFRNavigationController.m (userThemeDidChange, refreshTheme: the animated "snow" image behind the navigation
// bar, `:85-90, 134-139`) and Classes/HFRplusAppDelegate.m (setTheme `:363-388`, the snow block at 382-388) @ 87fe0d1c.
// Differences (GAP-147): procedural snow falling over the content, not frames in the bar.
extension View {
    /// The seasonal layer of the app root (LOT-166): the active theme's decorations over the content, and the arrival alert
    /// once nothing stands in its way (`isCovered`: the app lock; sheets and the keyboard are checked here, THEMES.md §4 rule 5).
    func seasonalDecorations(_ model: SeasonalThemeModel, isCovered: @escaping @MainActor () -> Bool) -> some View {
        modifier(SeasonalDecorationsModifier(model: model, isCovered: isCovered))
            .modifier(SeasonalArrivalAlert(model: model, isCovered: isCovered))
    }
}

private struct SeasonalDecorationsModifier: ViewModifier {
    let model: SeasonalThemeModel
    let isCovered: @MainActor () -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            // The Samain art on the screens' backgrounds fades while the witch sweeps (`SamainBackdrop`).
            .environment(\.seasonalDecorationsHidden, model.packing.hidesDecorations)
            .overlay {
                // Drawn until the packing elves have taken it down (PR 3); they fade while the elves play. Noël abusé has them too
                // (#1617): it forces the dark appearance, so its flakes are white on its green.
                if model.drawsNoelSnow { // false while Legacy suppresses the overlays (`drawnTheme`)
                    ZStack {
                        NoelSnowLayer(falls: model.snowFalls && !reduceMotion)
                        NoelBottomDrifts()
                    }
                    // The keyboard moves none of it: the pile stays where it is (#1625).
                    .ignoresSafeArea(.keyboard)
                    .opacity(model.packing.hidesDecorations ? 0 : 1)
                    .animation(.easeIn(duration: NoelPackingModel.duration * 0.6), value: model.packing.hidesDecorations)
                }
            }
            // The sleigh crosses on any theme but Legacy (25–26/12, automatic themes off); the small objects in Noël soft and Noël
            // abusé; 14 July (LOT-194). Legacy draws none of them (#1842): the layers are gone, so their watches stop.
            .overlay { if !model.suppressesOverlays { NoelBand { NoelCrossingLayer(seasonal: model, isCovered: isCovered) } } }
            .overlay { if !model.suppressesOverlays { NoelBand { NoelPackingLayer(seasonal: model, isCovered: isCovered) } } }
            .overlay { if !model.suppressesOverlays { NoelBand { FeteNationaleLayer(seasonal: model, isCovered: isCovered) } } }
    }
}

/// The band between the bars where decorations move: clear of the navigation bar with a large title, of the tab bar or toolbar,
/// of the status bar and of the home indicator (THEMES.md §4 rule 9).
struct NoelBand<Content: View>: View {
    /// Height kept clear at the top for the navigation bar and its large title (about 96 pt), and at the bottom for the tab bar.
    static var topBand: CGFloat { 104 }
    static var bottomBand: CGFloat { 64 }
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Self.topBand)
            content
            Color.clear.frame(height: Self.bottomBand)
        }
    }
}

/// Light falling snow, in the band between the bars (`NoelBand`), so that no button, badge, status bar or home
/// indicator is covered (THEMES.md §4 rule 9); never touched, never read by VoiceOver. The flakes are a Core Animation emitter
/// (`SnowEmitterView`), so they fall on at the same pace while a list or the reader scrolls, with no main-thread work per frame
/// (#1616, LESSONS 49).
struct NoelSnowLayer: View {
    /// Flakes fall; without it (Reduce Motion, « Animations de saison » off) none is drawn. Piled snow is static and drawn apart
    /// (`NoelSnowPile.swift`), off the rows' text.
    let falls: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        NoelBand {
            if falls {
                SnowEmitterView(
                    color: flakeColor, paused: SnowEmission.isPaused(active: scenePhase == .active, lowPower: lowPower)
                )
                .transition(.opacity)
            } else {
                Color.clear
            }
        }
        // Flakes that come back after Reduce Motion or the setting was off fade in instead of appearing at once.
        .animation(.easeIn(duration: 0.6), value: falls)
        // The keyboard resizes nothing: a new band size would lay the flakes out again (#1616).
        .ignoresSafeArea(.keyboard)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange) {
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }

    /// A blue-grey in light, so flakes show on white; white in dark (≥ 3:1 on the dark surfaces, THEMES.md §4 rule 7).
    private var flakeColor: UIColor {
        scheme == .dark ? .white : UIColor(red: 0.55, green: 0.66, blue: 0.80, alpha: 1)
    }
}
