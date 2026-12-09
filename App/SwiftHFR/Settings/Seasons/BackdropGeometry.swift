import SwiftUI
import UIKit

/// Where a screen background's art is laid out (#1469): the screen's size with its insets, and how the layer is moved so that the
/// layout's coordinates are the screen's. A navigation container's background runs under the bars and reports no insets (measured:
/// all zero on an iPhone 18 Pro, a 402 x 874 frame at the window's origin), yet the bars are there: the edges it touches take the
/// insets of its own window. A background that does report insets starts at the safe area: its size and origin are corrected, as
/// they always were. Pure, so the choice is tested.
nonisolated struct BackdropGeometry: Equatable {
    /// The window's insets and height, as its own view reads them.
    struct Window: Equatable {
        var insets: EdgeInsets
        var height: CGFloat

        /// The window of the scenes that is the size of `size`, the key one first: the way to the insets when the probe view is
        /// not built (measured: a tab's navigation container never builds the representable of its background), read again
        /// whenever the background's size changes, so a rotation follows.
        @MainActor static func ofScreen(sized size: CGSize) -> Window? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let windows = scenes.flatMap(\.windows).filter {
                abs($0.bounds.width - size.width) < 1 && abs($0.bounds.height - size.height) < 1
            }
            guard let found = windows.first(where: \.isKeyWindow) ?? windows.first else { return nil }
            let safe = found.safeAreaInsets
            return Window(
                insets: EdgeInsets(top: safe.top, leading: safe.left, bottom: safe.bottom, trailing: safe.right), height: size.height
            )
        }
    }

    /// The screen's size, insets included, and its top and bottom insets.
    var size: CGSize
    var top: CGFloat
    var bottom: CGFloat
    /// How far to move the layer.
    var offset: CGSize
    /// False while a background that reports no insets has not heard from its window yet: art placed by the insets waits, it is
    /// never drawn at a guessed zero (the web would sit beside the battery).
    var isKnown: Bool

    /// `reported` and `proxy` are the background's own (a `GeometryReader`'s insets and size), `frame` is its frame in window
    /// coordinates, `window` the insets of its window or nil while they are not known.
    init(reported: EdgeInsets, proxy: CGSize, frame: CGRect, window: Window?) {
        let bleeds = reported.top == 0 && reported.bottom == 0 && reported.leading == 0 && reported.trailing == 0
        if bleeds {
            size = proxy
            top = window.map { frame.minY < 0.5 ? $0.insets.top : 0 } ?? 0
            bottom = window.map { frame.maxY > $0.height - 0.5 ? $0.insets.bottom : 0 } ?? 0
            offset = .zero
            isKnown = window != nil
        } else {
            isKnown = true
            size = CGSize(
                width: proxy.width + reported.leading + reported.trailing,
                height: proxy.height + reported.top + reported.bottom
            )
            top = reported.top
            bottom = reported.bottom
            offset = CGSize(width: -reported.leading, height: -reported.top)
        }
    }
}

/// A screen background's geometry for its content: reads the insets from the view's own window (not the first scene's key window:
/// with several iPad windows that can be another one) and again when they change (rotation, a resize).
struct BackdropReader<Content: View>: View {
    @ViewBuilder let content: (BackdropGeometry) -> Content
    @State private var window: BackdropGeometry.Window?

    var body: some View {
        GeometryReader { proxy in
            content(BackdropGeometry(
                reported: proxy.safeAreaInsets, proxy: proxy.size, frame: proxy.frame(in: .global),
                window: window ?? BackdropGeometry.Window.ofScreen(sized: proxy.size)
            ))
            .background(WindowInsetsProbe(window: $window))
        }
    }
}

/// An invisible view that reports its window's safe area insets and height, and reports again when they change.
private struct WindowInsetsProbe: UIViewRepresentable {
    @Binding var window: BackdropGeometry.Window?

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        defer { view.start() }
        view.onChange = { value in
            // Not during a view update.
            Task { @MainActor in
                if window != value { window = value }
            }
        }
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {}

    final class ProbeView: UIView {
        var onChange: ((BackdropGeometry.Window?) -> Void)?
        /// A window's safe area insets are read as zero until its first layout, and nothing tells a background that ignores the
        /// safe area when they change (a rotation): the probe reads them again every so often while it lives.
        private var polling: Task<Void, Never>?

        func start() {
            polling?.cancel()
            polling = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                while !Task.isCancelled {
                    guard let self else { return }
                    report()
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        }

        /// A navigation container's background is not always in a window of its own when SwiftUI builds it (measured: no
        /// `didMoveToWindow` with a window inside a tab's navigation stack): then the window of the active scene.
        private var screenWindow: UIWindow? {
            if let window { return window }
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
            return scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
        }

        private func report() {
            guard let target = screenWindow else { return }
            let safe = target.safeAreaInsets
            onChange?(BackdropGeometry.Window(
                insets: EdgeInsets(top: safe.top, leading: safe.left, bottom: safe.bottom, trailing: safe.right),
                height: target.bounds.height
            ))
        }
    }
}
