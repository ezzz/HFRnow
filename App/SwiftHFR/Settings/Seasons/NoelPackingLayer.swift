import SwiftUI
import UIKit

/// The packing elves of one scene, in the band between the bars (THEMES.md §4 rules 3–9, §5): once `NoelPackingModel` has a
/// packing waiting, it asks every half second until the screen is clear, plays the elves with « Allez on remballe » for at most
/// 5 s while the decorations fade, and ends them on a tap or as soon as the keyboard, a sheet, an alert or the lock comes up.
struct NoelPackingLayer: View {
    let seasonal: SeasonalThemeModel
    let isCovered: @MainActor () -> Bool
    @State private var scene = SceneScreen()

    private var packing: NoelPackingModel { seasonal.packing }

    var body: some View {
        GeometryReader { proxy in
            if packing.isPlaying(in: scene.id) {
                let windowHeight = scene.window.window?.bounds.height ?? proxy.size.height
                // Noël's elves, or Samain's witch sweeping the decorations away (LOT-191).
                switch PackingOverlay(theme: packing.current?.theme) {
                case .witch: WitchSweep(area: proxy.size, windowHeight: windowHeight) { packing.finish() }
                case .elves: NoelElves(area: proxy.size, windowHeight: windowHeight) { packing.finish() }
                }
            }
        }
        .task(id: packing.current != nil) {
            await packing.overlay.watch(scene: scene, duration: NoelPackingModel.duration) {
                seasonal.dropOverlaysOutOfSeason()
                return packing.start(for: scene.id, screen: scene.state, animationsAllowed: seasonal.animationsAllowed) != nil
            } announce: {
                AccessibilityNotification.Announcement("Allez on remballe").post()
            }
        }
        .sceneScreenWatch(
            scene, isCovered: isCovered,
            onKeyboardShow: { packing.screenChanged(for: scene.id, screen: scene.state) },
            onPhase: { packing.sceneChanged(scene.id, active: $0) },
            onRelease: { packing.release(scene: scene.id) }
        )
    }
}

/// The elves rising from the band's bottom edge, packing and going back down, with « Allez on remballe » above them; redrawn
/// every frame only while they play (one view per packing). A tap anywhere in the band ends them (THEMES.md §4 rule 3).
private struct NoelElves: View {
    let area: CGSize
    let windowHeight: CGFloat
    let close: () -> Void
    @State private var begin = Date()

    var body: some View {
        ZStack {
            TimelineView(.animation) { timeline in
                let progress = timeline.date.timeIntervalSince(begin) / NoelPackingModel.duration
                let frames = NoelPackingLayout.frames(in: area, windowHeight: windowHeight, progress: progress)
                ZStack {
                    ForEach(frames.enumerated(), id: \.offset) { elf in
                        Image("NoelElf")
                            .resizable()
                            .frame(width: elf.element.width, height: elf.element.height)
                            .position(x: elf.element.midX, y: elf.element.midY)
                    }
                    Text("Allez on remballe")
                        .font(.headline)
                        .padding()
                        .background(.regularMaterial, in: .capsule)
                        .opacity(NoelPackingLayout.rise(at: progress))
                }
                .frame(width: area.width, height: area.height)
            }
            Button(action: close) {
                Color.clear.contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(width: area.width, height: area.height)
        .clipped()
        .accessibilityHidden(true)
    }
}
