import SwiftUI

/// Where and how large the ⓘ bubble is drawn in a window (#1457, operator 2026-11-28): never wider than 75 % of the window,
/// as wide as that (and a readable measure) allows, so its shape follows the orientation: in portrait a long text runs taller
/// than wide, in landscape the same text is wider than tall. It grows in height for a long text; only a text taller than the
/// window's safe height (accessibility text sizes) scrolls inside it.
struct InfoBubbleGeometry: Equatable {
    /// The largest share of the window's width the bubble takes (operator, #1457).
    static let maximumWidthShare: CGFloat = 0.75
    /// A readable line length: on an iPad in landscape, 75 % of the window would make lines too long to read.
    static let readableWidth: CGFloat = 560
    /// Between the bubble and the window's safe edges, and between the bubble and its ⓘ.
    static let margin: CGFloat = 12

    let window: CGSize
    let safeArea: EdgeInsets

    /// The bubble's width: 75 % of the window, capped at a readable measure and at the safe width.
    var width: CGFloat {
        let safeWidth = window.width - safeArea.leading - safeArea.trailing - 2 * Self.margin
        return max(0, min(window.width * Self.maximumWidthShare, Self.readableWidth, safeWidth))
    }

    /// The tallest the bubble may be: the window's safe height. A taller content scrolls inside it.
    var maximumHeight: CGFloat {
        max(0, window.height - safeArea.top - safeArea.bottom - 2 * Self.margin)
    }

    /// The bubble's top-left corner for a bubble of `size` opened from an ⓘ at `anchor` (both in window points): under the ⓘ
    /// when it fits there, else above it, else level with it on its leading side, kept inside the safe area. Its trailing edge
    /// lines up with the ⓘ's, since every ⓘ sits at the trailing end of its row.
    func origin(for size: CGSize, anchor: CGRect) -> CGPoint {
        let top = safeArea.top + Self.margin
        let bottom = window.height - safeArea.bottom - Self.margin
        let leading = safeArea.leading + Self.margin
        let trailing = window.width - safeArea.trailing - Self.margin
        let x = Self.clamp(anchor.maxX - size.width, leading, trailing - size.width)
        if anchor.maxY + Self.margin + size.height <= bottom {
            return CGPoint(x: x, y: anchor.maxY + Self.margin)
        }
        if anchor.minY - Self.margin - size.height >= top {
            return CGPoint(x: x, y: anchor.minY - Self.margin - size.height)
        }
        // No room under or above: level with the ⓘ, on its leading side when the bubble clears it.
        let y = Self.clamp(anchor.midY - size.height / 2, top, bottom - size.height)
        let beside = anchor.minX - Self.margin - size.width
        return CGPoint(x: beside >= leading ? beside : x, y: y)
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        max(low, min(value, max(low, high)))
    }
}

/// The bubble's card: `width` wide, as tall as its content, or `maximumHeight` with the content scrolling when it is taller.
struct InfoBubbleCard<Content: View>: View {
    let geometry: InfoBubbleGeometry
    @ViewBuilder let content: () -> Content

    var body: some View {
        InfoBubbleCardLayout(width: geometry.width, maximumHeight: geometry.maximumHeight) {
            // The first that fits at the card's width wins: the content as is at every default size; scrolling only when the
            // text is taller than the window (accessibility sizes, #1457).
            ViewThatFits(in: .vertical) {
                content()
                ScrollView { content() }
            }
        }
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.separator, lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.2), radius: 16, y: 4)
    }
}

/// Proposes the card's width and its maximum height to the content, and takes the content's height (never more than the maximum).
struct InfoBubbleCardLayout: Layout {
    let width: CGFloat
    let maximumHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: maximumHeight)).height ?? 0
        return CGSize(width: width, height: min(height, maximumHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: bounds.height))
    }
}

/// Places the backdrop over the whole window and the card at `InfoBubbleGeometry.origin`.
private struct InfoBubblePlacement: Layout {
    let geometry: InfoBubbleGeometry
    let anchor: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        let size = subviews[1].sizeThatFits(.unspecified)
        let origin = geometry.origin(for: size, anchor: anchor)
        subviews[1].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: ProposedViewSize(size))
    }
}

/// The bubble over the whole window (#1457): a clear backdrop that closes it on a tap, and the card near the ⓘ. VoiceOver moves
/// into the card, reads its whole text, and closes it with the escape gesture or the « Fermer » action.
struct InfoBubbleOverlay<Content: View>: View {
    /// The ⓘ's frame in window points.
    let anchor: CGRect
    let dismiss: () -> Void
    /// Told the card's frame in window points each time it changes (hosted tests measure the placed bubble with it).
    var reportsCardFrame: ((CGRect) -> Void)?
    @ViewBuilder let content: () -> Content
    @AccessibilityFocusState private var isCardFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isShown = false

    init(
        anchor: CGRect, dismiss: @escaping () -> Void, reportsCardFrame: ((CGRect) -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.anchor = anchor
        self.dismiss = dismiss
        self.reportsCardFrame = reportsCardFrame
        self.content = content
    }

    var body: some View {
        // Read inside the safe area for its insets; the placement then covers the whole window, whose origin is the ⓘ's.
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let window = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom
            )
            let geometry = InfoBubbleGeometry(window: window, safeArea: insets)
            InfoBubblePlacement(geometry: geometry, anchor: anchor) {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: dismiss)
                    .accessibilityHidden(true)
                InfoBubbleCard(geometry: geometry, content: content)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(named: "Fermer", dismiss)
                    // On the focused element itself: VoiceOver sends the escape gesture there, then up its ancestors.
                    .accessibilityAction(.escape, dismiss)
                    .accessibilityFocused($isCardFocused)
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { reportsCardFrame?($0) })
                    .opacity(isShown ? 1 : 0)
                    // Reduce Motion: a fade only.
                    .scaleEffect(isShown || reducesMotion ? 1 : 0.96)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.15)) { isShown = true }
            isCardFocused = true
        }
    }
}
