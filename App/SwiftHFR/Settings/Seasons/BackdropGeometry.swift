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
    }

    /// The screen's size, insets included, and its top and bottom insets.
    var size: CGSize
    var top: CGFloat
    var bottom: CGFloat
    /// How far to move the layer.
    var offset: CGSize

    /// `reported` and `proxy` are the background's own (a `GeometryReader`'s insets and size), `frame` is its frame in window
    /// coordinates, `window` the insets of its window or nil while they are not known.
    init(reported: EdgeInsets, proxy: CGSize, frame: CGRect, window: Window?) {
        let bleeds = reported.top == 0 && reported.bottom == 0 && reported.leading == 0 && reported.trailing == 0
        if bleeds {
            size = proxy
            top = window.map { frame.minY < 0.5 ? $0.insets.top : 0 } ?? 0
            bottom = window.map { frame.maxY > $0.height - 0.5 ? $0.insets.bottom : 0 } ?? 0
            offset = .zero
        } else {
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
                reported: proxy.safeAreaInsets, proxy: proxy.size, frame: proxy.frame(in: .global), window: window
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
        view.onChange = { value in
            // Not during a view update.
            DispatchQueue.main.async { if window != value { window = value } }
        }
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {}

    final class ProbeView: UIView {
        var onChange: ((BackdropGeometry.Window?) -> Void)?

        private func report() {
            guard let window else {
                onChange?(nil)
                return
            }
            let safe = window.safeAreaInsets
            onChange?(BackdropGeometry.Window(
                insets: EdgeInsets(top: safe.top, leading: safe.left, bottom: safe.bottom, trailing: safe.right),
                height: window.bounds.height
            ))
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }
    }
}
